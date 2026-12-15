//! Two more statements send the rows that wait in a table's insert queue (corpus PR 1831, merged, not pinned yet;
//! session-system/row-version-writes/RowVersionBulkFlush.al:24-37, :49-52): a read of a waiting row's SystemRowVersion, and an Insert
//! or a Get in another company. They run through the assumption `insert-queue-other-sends`. A duplicate key shows the send: it
//! raises at the fifth row that waits, and the send starts that count again.

use al_testkit::{run_in, text};

const SRC: &str = r#"
table 69740 "IQS Row" { fields { field(1; Id; Integer) { } } keys { key(PK; Id) { Clustered = true; } } }
table 2000000006 Company { DataPerCompany = false; fields { field(1; Name; Text[30]) { } field(2; "Evaluation Company"; Boolean) { } field(3; "Display Name"; Text[250]) { } field(8000; Id; Guid) { } field(8005; "Business Profile Id"; Text[250]) { } } keys { key(PK; Name) { } } }
codeunit 69741 C
{
    local procedure Add(Id: Integer)
    var R: Record "IQS Row";
    begin
        R.Id := Id;
        R.Insert();
    end;

    local procedure Third(): Text
    begin
        asserterror begin
            Add(3);
            Add(4);
            Add(1);
            Error('waits');
        end;
        exit(CopyStr(GetLastErrorText() + '|' + GetLastErrorCode(), 1, 250));
    end;

    procedure NoSend(): Text
    begin
        Add(1);
        Add(2);
        exit(Third());
    end;

    procedure VersionRead(): Text
    var R: Record "IQS Row"; Copied: Record "IQS Row"; V: BigInteger;
    begin
        Add(1);
        R.Id := 2;
        R.Insert();
        Copied := R;
        V := Copied.SystemRowVersion;
        exit(Third());
    end;

    procedure OtherCompany(GetOnly: Boolean): Text
    var R: Record "IQS Row"; Company: Record Company;
    begin
        Company.Name := 'IQS B';
        Company.Insert();
        Add(1);
        Add(2);
        R.ChangeCompany('IQS B');
        if GetOnly then begin
            if R.Get(1) then;
        end else begin
            R.Id := 9;
            R.Insert();
        end;
        exit(Third());
    end;

    procedure InsertElsewhere(): Text begin exit(OtherCompany(false)); end;
    procedure GetElsewhere(): Text begin exit(OtherCompany(true)); end;
}
"#;

/// Without a send the duplicate is the fifth row that waits, and raises at its Insert.
#[test]
fn the_fifth_waiting_row_raises_without_a_send() {
    assert!(text(run_in(SRC, "C", "NoSend")).ends_with("|DB:RecordExists"));
}

#[test]
fn a_version_read_of_a_waiting_row_sends_the_queue() {
    assert!(text(run_in(SRC, "C", "VersionRead")).starts_with("waits|"));
}

#[test]
fn an_insert_or_get_in_another_company_sends_the_queue() {
    for routine in ["InsertElsewhere", "GetElsewhere"] {
        assert!(text(run_in(SRC, "C", routine)).starts_with("waits|"), "{routine}");
    }
}
