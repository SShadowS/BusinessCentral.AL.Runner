//! A field assigned before a later call on a partial record, and Delete and Rename of a record whose row changed behind it (al-runner issue
//! 11100; corpus PR 2503, datatypes/record/setloadfields/LateLoadAssignedFields.al, the same on every supported major). The test names carry
//! the letters of its cells.

use al_builtins::native::Signal;

const SRC: &str = r#"
table 50920 "AL Row"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Id; Integer) { }
        field(2; Name; Text[30]) { @TRIGGER }
        field(3; Amount; Integer) { }
        field(4; Data; Blob) { }
    }
    keys { key(PK; Id) { Clustered = true; } }
}
table 2000000006 Company
{
    DataPerCompany = false;
    fields
    {
        field(1; Name; Text[30]) { }
        field(2; "Evaluation Company"; Boolean) { }
        field(3; "Display Name"; Text[250]) { }
        field(8000; Id; Guid) { }
        field(8005; "Business Profile Id"; Text[250]) { }
    }
    keys { key(PK; Name) { } }
}
codeunit 50100 C
{
    // Load|State|Prep|Call|Reads, as the probe's Cell: the answer is the reads, the result with the error's code and quoted parts, and the
    // rows of both companies.
    procedure Cell(): Text
    var
        Row: Record "AL Row";
        Company: Record Company;
        Reads: Text;
        Result: Text;
        Rows: Text;
    begin
        Company.Name := 'B';
        Company.Insert();
        InsertRow('', 'own', 10);
        InsertRow('B', 'other', 200);
        case '@LOAD' of
            'Id': Row.SetLoadFields(Id);
            'NameAmount': Row.SetLoadFields(Name, Amount);
        end;
        Row.Get(1);
        case '@PREP' of
            'Assign': Row.Name := 'x';
            'Validate': Row.Validate(Name, 'y');
        end;
        ChangeState(Row);
        Commit();
        ClearLastError();
        asserterror begin
            Result := Call(Row);
            Reads := ReadAfter(Row);
            Rows := AllRows();
            Error('cell done');
        end;
        if GetLastErrorText() <> 'cell done' then begin
            Result := GetLastErrorCode();
            if Result in ['InconsistentRead', 'JustInTimeFieldLoad'] then
                Result += '(' + Quoted(GetLastErrorText()) + ')';
            Reads := ReadAfter(Row);
            Rows := AllRows();
        end;
        exit(Reads + Result + ' ' + Rows);
    end;

    // G9 and G10: what Next loads after a call on the row before it.
    procedure AfterNext(): Text
    var
        Row: Record "AL Row";
    begin
        InsertRow('', 'own', 10);
        Row.Get(1);
        Row.Id := 2;
        Row.Insert();
        Clear(Row);
        Row.SetLoadFields(Id);
        Row.FindSet();
        if '@CALL' = 'Load' then
            Row.LoadFields(Name)
        else
            Row.Validate(Name, 'y');
        Row.Next();
        exit(Format(Row.Id) + Format(Row.AreFieldsLoaded(Name)) + Format(Row.AreFieldsLoaded(Amount)));
    end;

    local procedure Quoted(Value: Text): Text
    var
        Parts: List of [Text];
    begin
        Parts := Value.Split('''');
        if GetLastErrorCode() = 'InconsistentRead' then
            exit(Parts.Get(2) + '|' + Parts.Get(6));
        exit(Parts.Get(2));
    end;

    local procedure ChangeState(var Row: Record "AL Row")
    var
        Changer: Record "AL Row";
    begin
        case '@STATE' of
            'Gone', 'OtherId':
                begin
                    Changer.Get(1);
                    Changer.Delete();
                    if '@STATE' = 'OtherId' then
                        InsertRow('', 'own', 10);
                end;
            'Modified':
                begin
                    Changer.Get(1);
                    Changer.Amount := 77;
                    Changer.Modify();
                end;
            'OtherCo': Row.ChangeCompany('B');
        end;
    end;

    local procedure Call(var Row: Record "AL Row"): Text
    begin
        case '@CALL' of
            'Load': Row.LoadFields(Name);
            'LoadUsed': exit(Format(Row.LoadFields(Name)));
            'LoadBoth': Row.LoadFields(Name, Amount);
            'Validate': Row.Validate(Name, 'y');
            'Delete': exit(Format(Row.Delete()));
            'DeleteStatement': Row.Delete();
            'Rename': exit(Format(Row.Rename(9)));
            'Modify':
                begin
                    Row.Amount := 55;
                    exit(Format(Row.Modify()));
                end;
        end;
        exit('ok');
    end;

    local procedure ReadAfter(var Row: Record "AL Row") Value: Text
    begin
        if '@READS'.Contains('n') then
            Value += Row.Name + ' ';
        if '@READS'.Contains('a') then
            Value += Format(Row.Amount) + ' ';
        if '@READS'.Contains('l') then
            Value += Format(Row.AreFieldsLoaded(Name)) + Format(Row.AreFieldsLoaded(Amount)) + ' ';
    end;

    local procedure AllRows(): Text begin exit(Describe('', 1) + ' ' + Describe('B', 1) + ' ' + Describe('', 9) + Describe('B', 9)); end;

    local procedure Describe(InCompany: Text; Id: Integer): Text
    var
        Row: Record "AL Row";
    begin
        if InCompany <> '' then
            Row.ChangeCompany(InCompany);
        if not Row.Get(Id) then
            exit('-');
        exit(Row.Name + '/' + Format(Row.Amount));
    end;

    local procedure InsertRow(InCompany: Text; Name: Text; Amount: Integer)
    var
        Row: Record "AL Row";
        OutStr: OutStream;
    begin
        if InCompany <> '' then
            Row.ChangeCompany(InCompany);
        Row.Id := 1;
        Row.Name := CopyStr(Name, 1, 30);
        Row.Amount := Amount;
        Row.Data.CreateOutStream(OutStr);
        OutStr.WriteText('blob');
        Row.Insert();
    end;
}
"#;

/// `load state prep call reads`.
fn cell(shape: &str) -> String {
    run("Cell", "", shape)
}

fn run(procedure: &str, trigger: &str, shape: &str) -> String {
    let parts: Vec<&str> = shape.split(' ').collect();
    let mut src = SRC.replace("@TRIGGER", trigger);
    for (at, name) in ["@LOAD", "@STATE", "@PREP", "@CALL", "@READS"].iter().enumerate() {
        src = src.replace(name, parts[at]);
    }
    match al_testkit::run_in(&src, "C", procedure) {
        Err(Signal::Error(e)) => format!("raised {}", e.message),
        Err(other) => format!("{other:?}"),
        ok => al_testkit::text(ok),
    }
}

fn check(cells: &[(&str, &str)]) {
    let mut wrong = Vec::new();
    for (shape, want) in cells {
        let got = cell(shape);
        if got != *want {
            wrong.push(format!("{shape}: {got}\n   want {want}"));
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

const ROWS: &str = "own/10 other/200 --";

/// A1 to A7: an assigned field is not loaded, a read or a Validate of it loads nothing, and LoadFields, Delete and Rename load as if it were
/// not assigned but keep its value.
#[test]
fn issue_11100_an_assigned_field_stays_not_loaded_and_keeps_its_value() {
    check(&[
        ("Id Unchanged Assign None l", &format!("NoNo ok {ROWS}")),
        ("Id Unchanged Assign None nl", &format!("x NoNo ok {ROWS}")),
        ("Id Unchanged Assign Load nl", &format!("x YesYes ok {ROWS}")),
        ("Id Unchanged Assign LoadUsed n", &format!("x Yes {ROWS}")),
        ("Id Gone Assign LoadUsed n", "x No - other/200 --"),
        (
            "Id OtherCo Assign LoadUsed n",
            &format!("x InconsistentRead($systemId|Name) {ROWS}"),
        ),
        ("Id Unchanged Assign LoadBoth na", &format!("x 10 ok {ROWS}")),
        (
            "Id Gone Assign LoadBoth n",
            "x JustInTimeFieldLoad(Name, Amount) - other/200 --",
        ),
        (
            "Id OtherCo Assign LoadBoth n",
            &format!("x InconsistentRead($systemId|Name, Amount) {ROWS}"),
        ),
        ("Id Gone Assign Load n", "x JustInTimeFieldLoad(Name) - other/200 --"),
        ("Id Unchanged Assign Validate n", &format!("y ok {ROWS}")),
        ("Id Gone Assign Validate n", "y ok - other/200 --"),
        ("Id OtherCo Assign Validate n", &format!("y ok {ROWS}")),
        ("Id Unchanged Assign Delete -", "Yes - other/200 --"),
        ("Id Unchanged Assign Rename -", "Yes - other/200 x/10-"),
    ]);
}

/// B1 to B3: a Validate that is the first write loads every field first.
#[test]
fn issue_11100_a_validate_of_a_field_not_loaded_loads_the_row() {
    check(&[
        ("Id Unchanged Validate None l", &format!("YesYes ok {ROWS}")),
        ("Id Unchanged Validate Load n", &format!("y ok {ROWS}")),
        ("Id Gone Validate None n", "y ok - other/200 --"),
        ("Id Gone Validate LoadUsed -", "Yes - other/200 --"),
    ]);
}

/// C, D and E: with only the Blob left out, or the whole row read, a row another variable wrote since raises DB:RecordChanged.
#[test]
fn issue_11100_a_write_through_a_record_whose_row_changed_raises_record_changed() {
    let mut cells = Vec::new();
    for load in ["NameAmount", "All"] {
        for state in ["OtherId", "OtherCo", "Modified"] {
            for call in ["Delete", "DeleteStatement", "Rename", "Modify"] {
                let rows = if state == "Modified" {
                    "own/77 other/200 --"
                } else {
                    ROWS
                };
                cells.push((format!("{load} {state} - {call} -"), format!("DB:RecordChanged {rows}")));
            }
        }
    }
    let cells: Vec<(&str, &str)> = cells.iter().map(|(a, b)| (a.as_str(), b.as_str())).collect();
    check(&cells);
}

/// G2 and G3: a Validate that runs an OnValidate trigger loads nothing, and the field holds its new value.
#[test]
fn issue_11100_a_validate_with_a_trigger_holds_the_value_and_loads_nothing() {
    let trigger = "trigger OnValidate() var Counter: Integer; begin Counter += 1; end;";
    for (shape, want) in [
        ("Id Unchanged Validate None l", format!("NoNo ok {ROWS}")),
        ("Id Gone Validate None n", "y ok - other/200 --".into()),
    ] {
        assert_eq!(run("Cell", trigger, shape), want, "{shape}");
    }
}

/// G9 and G10: the field a Validate or LoadFields loaded joins the load set of the next fetch.
#[test]
fn issue_11100_a_field_loaded_late_joins_the_next_fetch() {
    for call in ["Load", "Validate"] {
        assert_eq!(run("AfterNext", "", &format!("- - - {call} -")), "2YesNo", "{call}");
    }
}
