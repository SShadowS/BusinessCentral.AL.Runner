//! Partial records whose row another variable deleted or replaced: the errors BC raises when it loads the missing fields
//! (corpus:"LT PG Jit Load Gone", al-runner issue 6924).

use crate::Session;
use crate::hostvalues::SYSTEM_CREATED_AT;
use crate::records::Rec;
use crate::transactions::al_error_code;
use al_builtins::assumptions::{Assumption, assume};
use al_builtins::native::Signal;
use al_builtins::record_op::RecordOp;
use al_builtins::value::{FieldSet, Value};
use al_data::{Store, TableDef};

const FIRST_SYSTEM_FIELD: u32 = 2_000_000_000;
const SYSTEM_ID: u32 = 2_000_000_000;
const ROW_VERSION: u32 = 2_000_000_005;

/// A partial record and the stored row under its key.
struct LatePartial {
    table: std::sync::Arc<TableDef>,
    fields: Vec<Value>,
    have: FieldSet,
    fetched: Option<std::rc::Rc<Vec<Value>>>,
    row: Option<al_data::Row>,
}

impl LatePartial {
    /// What the record holds and what it fetched.
    fn buffer(&self) -> (&[Value], Option<&[Value]>) {
        (&self.fields, self.fetched.as_deref().map(Vec::as_slice))
    }
}

/// [`Session::late_load_error`]: the row is gone, or it is another row. `pinned`: a corpus test pins the name in it for a read in the
/// session company.
pub(crate) enum LateLoadError {
    Gone(Signal),
    Inconsistent { error: Signal, pinned: bool },
}

/// What a Rename or Delete of a record finds before it writes ([`Session::write_late_load`]).
#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum LateWrite {
    /// The row is gone.
    NoRow,
    /// The record holds every field of the row but a Blob: nothing is loaded late.
    Held,
    /// The missing fields come from the row now.
    Loads,
}

impl Session {
    /// The row under `pk` that a later load of a partial record reads: the row of the company the record has at that moment, also when
    /// ChangeCompany came after the fetch (corpus PR 2461, LateLoadOtherCompany.al, L1 to L4, L6 to L12 and G1 to G5).
    pub(crate) fn late_load_row(
        &mut self,
        rec: &Rec,
        t: &TableDef,
        pk: &[Value],
    ) -> Result<Option<al_data::Row>, Signal> {
        let cx = self.cx_for(rec, t)?;
        let session = self.cx.clone();
        self.note_row_code_read();
        let store = self.store_for(rec)?;
        let row_in = |cx| (store.get(cx, t, pk)).map_err(|e| Signal::unsupported(format!("{e}")));
        let row = row_in(&cx)?;
        // The test rests on the company of the load only where the session company gives another answer.
        if t.per_company
            && cx.company != session.company
            && !crate::companies::same_row(row.as_deref(), row_in(&session)?.as_deref())
        {
            assume(Assumption::LateLoadRecordCompany);
        }
        Ok(row)
    }

    /// The error BC raises before it loads `names` late, the fields a call needs and the record does not hold; `None` when it loads
    /// them. `row` is what [`Session::late_load_row`] found.
    ///
    /// - The row is gone: the JIT loading error ([`Session::jit_row_gone`]).
    /// - Another row under the same key: InconsistentRead, naming what differs. A Blob that only one of the two rows holds comes first
    ///   (corpus PR 2461, L14, L16, L17, H1, H2), then the SystemId (P170JitLoadGone.al:1006-1020
    ///   PG_RowDeletedAndInsertedAgainWithSameKey; L10, L11), then SystemCreatedAt (L13, L15).
    pub(crate) fn late_load_error(
        &self,
        t: &TableDef,
        (fields, fetched): (&[Value], Option<&[Value]>),
        row: Option<&[Value]>,
        names: &[usize],
    ) -> Result<Option<LateLoadError>, Signal> {
        if names.is_empty() {
            return Ok(None);
        }
        let Some(row) = row else {
            return Ok(Some(LateLoadError::Gone(self.jit_row_gone(t, fields, names)?)));
        };
        let differs = |id: u32| {
            let at = t.fields.iter().position(|f| f.id == id);
            at.is_some_and(|at| !fields[at].identical(&row[at]))
        };
        let (other_id, other_time) = (differs(SYSTEM_ID), differs(SYSTEM_CREATED_AT));
        if !other_id && !other_time {
            return Ok(None);
        }
        let holds = |v: &Value| matches!(v, Value::Blob(b) if !b.borrow().bytes.is_empty());
        let blob = fetched.and_then(|f| {
            (0..t.fields.len())
                .find(|&p| t.fields[p].stored && matches!(row[p], Value::Blob(_)) && holds(&f[p]) != holds(&row[p]))
        });
        let (changed, pinned) = match blob {
            Some(p) => (t.fields[p].name.as_str(), false),
            None if other_id => ("$systemId", true),
            None => ("SystemCreatedAt", false),
        };
        let key = self.identification(t, fields)?;
        let error = al_error_code(
            &format!(
                "The field '{changed}' on table '{}' has changed in the database between initial and JIT load. The fields causing the JIT load are: '{}'.\\\\The error may be transient if multiple users are editing the same record or permanent if the same user edits the record while keeping an old record.\\\\Identification values: '{key}'\\    ",
                self.caption(t),
                crate::partial::field_names(t, names)
            ),
            "InconsistentRead",
        );
        Ok(Some(LateLoadError::Inconsistent { error, pinned }))
    }

    /// The partial record `rec` with the row a late load finds now; `None` when the record is not partial or does not hold the row's key.
    fn late_partial(&mut self, rec: &Rec) -> Result<Option<LatePartial>, Signal> {
        let (have, held, fetched) = {
            let r = rec.borrow();
            match &r.load.buffer {
                Some(b) if r.load.partial && !b.cleared && !b.init && !matches!(b.have, FieldSet::All) => {
                    (b.have.clone(), b.row.clone(), b.fetched.0.clone())
                }
                _ => return Ok(None),
            }
        };
        let table = self.table(rec)?;
        let fields = rec.borrow().fields.clone();
        if held.as_deref() != Some(crate::partial::row_id(&table, &fields).as_str()) {
            return Ok(None);
        }
        let pk = Self::sql_key(rec, &table, &fields);
        let row = self.late_load_row(rec, &table, &pk)?;
        Ok(Some(LatePartial {
            table,
            fields: fields.into_vec(),
            have,
            fetched,
            row,
        }))
    }

    /// A Validate of a field that is neither loaded nor assigned, on a partial record: BC loads every missing field first, as a read of
    /// that field does (corpus PR 2503, B1 to B3), and raises the error of that load naming the field (P170JitLoadGone.al:618-632
    /// PG_Validate_FieldWithoutTrigger, a row that is gone; corpus PR 2461, LateLoad_Validate_*, another row). An assigned field loads
    /// nothing (corpus PR 2503, A6; corpus PR 2461, M1 and M2). A key changed since the fetch is not measured: nothing happens here.
    pub(crate) fn validate_late_load(&mut self, rec: &Rec, pos: usize) -> Result<(), Signal> {
        let t = self.table(rec)?;
        let late = {
            let r = rec.borrow();
            let f = &t.fields[pos];
            f.stored
                && f.id < FIRST_SYSTEM_FIELD
                && !matches!(r.fields[pos], Value::Blob(_))
                && !crate::partial::holds_field(&r, pos)
                && r.load.buffer.as_ref().and_then(|b| b.row.as_deref())
                    == Some(crate::partial::row_id(&t, &r.fields).as_str())
        };
        if !late {
            return Ok(());
        }
        let loaded = self.load_missing_fields(rec, Some(pos));
        if !matches!(&loaded, Err(Signal::Error(e)) if e.code == "JustInTimeFieldLoad") {
            assume(Assumption::LateLoadRecordCompany);
        }
        loaded
    }

    /// The late load of a Delete ([`Session::write_late_load`]), then the missing fields of the row it deletes. A record that lacks no
    /// field but a Blob loads nothing late: it keeps the row version it read, and the Delete itself finds the row changed (corpus PR
    /// 2461, N11, N12 and N15; corpus PR 2503, C and E).
    pub(crate) fn delete_late_load(&mut self, rec: &Rec) -> Result<(), Signal> {
        let late = self.write_late_load(rec, RecordOp::Delete)?;
        if late == LateWrite::NoRow {
            return Ok(());
        }
        let t = self.table(rec)?;
        let version = t.fields.iter().position(|f| f.id == ROW_VERSION);
        let read = version.map(|i| rec.borrow().fields[i].clone());
        self.load_missing_fields(rec, None)?;
        if late == LateWrite::Held
            && let (Some(i), Some(read)) = (version, read)
            && !rec.borrow().fields[i].identical(&read)
        {
            assume(Assumption::LateLoadRecordCompany);
            rec.borrow_mut().fields[i] = read;
        }
        Ok(())
    }

    /// A Rename or Delete of a partial record loads every unloaded field first, except a Blob, and raises the error of that load naming
    /// them all in field order: P170JitLoadGone.al:653-666 PG_Rename_AfterGone; corpus PR 2461, LateLoad_Rename_*, LateLoad_Delete_*,
    /// B1 to B4, G4 and G5. With only a Blob unloaded nothing is loaded, and the call itself finds the row or not (D1 to D4).
    pub(crate) fn write_late_load(&mut self, rec: &Rec, method: RecordOp) -> Result<LateWrite, Signal> {
        let Some(p) = self.late_partial(rec)? else {
            return Ok(LateWrite::Loads);
        };
        let (blobs, names): (Vec<usize>, Vec<usize>) = (0..p.table.fields.len())
            .filter(|&f| p.table.fields[f].stored && p.table.fields[f].id < FIRST_SYSTEM_FIELD && !p.have.contains(f))
            .partition(|&f| matches!(p.fields[f], Value::Blob(_)));
        match self.late_load_error(&p.table, p.buffer(), p.row.as_deref(), &names)? {
            None => {
                if p.row.is_none() && !blobs.is_empty() {
                    assume(Assumption::LateLoadRecordCompany);
                }
                Ok(match p.row {
                    None => LateWrite::NoRow,
                    Some(_) if names.is_empty() => LateWrite::Held,
                    Some(_) => LateWrite::Loads,
                })
            }
            Some(LateLoadError::Gone(e)) if method == RecordOp::Rename && blobs.is_empty() => Err(e),
            Some(LateLoadError::Gone(error) | LateLoadError::Inconsistent { error, .. }) => Err(assumed(error)),
        }
    }
}

/// `error`, raised through the assumption.
fn assumed(error: Signal) -> Signal {
    assume(Assumption::LateLoadRecordCompany);
    error
}
