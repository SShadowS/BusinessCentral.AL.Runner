// A field assigned before a later call on a partial record, and writes through a record whose row changed behind it (al-runner issue 11100).
// The names start with the labels in the CLAIM lines of corpus PR 2503, LateLoadAssignedFields.al.
table 53803 "NLL Assign Row"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Id; Integer) { }
        field(2; Name; Text[30]) { }
        field(3; Amount; Integer) { }
        field(4; Data; Blob) { }
    }
    keys { key(PK; Id) { Clustered = true; } }
}
codeunit 53804 "NLL Assigned Tests"
{
    Subtype = Test;

    var
        OtherCo: Label 'NLL Other Co', Locked = true;

    [Test]
    procedure A2() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'None', 'nl'), 'x NoNo ok own/10 other/200 --'); end;

    [Test]
    procedure A6_Unchanged() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'Validate', 'n'), 'y ok own/10 other/200 --'); end;

    [Test]
    procedure A6_Gone() begin Equal(Cell('Id', 'Gone', 'Assign', 'Validate', 'n'), 'y ok - other/200 --'); end;

    [Test]
    procedure A6_OtherCo() begin Equal(Cell('Id', 'OtherCo', 'Assign', 'Validate', 'n'), 'y ok own/10 other/200 --'); end;

    [Test]
    procedure A7_Delete() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'Delete', ''), 'Yes - other/200 --'); end;

    [Test]
    procedure A7_Rename() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'Rename', ''), 'Yes - other/200 x/10-'); end;

    [Test]
    procedure B1() begin Equal(Cell('Id', 'Unchanged', 'Validate', 'None', 'l'), 'YesYes ok own/10 other/200 --'); end;

    [Test]
    procedure B3_Read() begin Equal(Cell('Id', 'Gone', 'Validate', 'None', 'n'), 'y ok - other/200 --'); end;

    [Test]
    procedure G1() begin Equal(Cell('Id', 'Unchanged', '', 'Load', 'l'), 'YesYes ok own/10 other/200 --'); end;

    [Test]
    procedure G6() begin Equal(Cell('AllOlder', 'OtherCo', '', 'Delete', ''), 'Yes own/10 - --'); end;

    [Test]
    procedure G8() begin Equal(Cell('AllOlder', 'OtherCo', '', 'Modify', ''), 'Yes own/10 own/55 --'); end;

    [Test]
    procedure Blob_OtherId_Delete() begin Equal(Cell('NameAmount', 'OtherId', '', 'Delete', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Blob_Modified_Delete() begin Equal(Cell('NameAmount', 'Modified', '', 'Delete', ''), 'DB:RecordChanged own/77 other/200 --'); end;

    [Test]
    procedure Whole_OtherId_Delete() begin Equal(Cell('All', 'OtherId', '', 'Delete', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_OtherId_Modify() begin Equal(Cell('All', 'OtherId', '', 'Modify', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_OtherCo_Delete() begin Equal(Cell('All', 'OtherCo', '', 'Delete', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_OtherCo_Modify() begin Equal(Cell('All', 'OtherCo', '', 'Modify', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_Modified_Delete() begin Equal(Cell('All', 'Modified', '', 'Delete', ''), 'DB:RecordChanged own/77 other/200 --'); end;

    [Test]
    procedure Whole_Modified_Modify() begin Equal(Cell('All', 'Modified', '', 'Modify', ''), 'DB:RecordChanged own/77 other/200 --'); end;

    [Test]
    procedure G9() begin Equal(AfterNext('Validate'), '2YesNo'); end;

    // Last: main refuses these, and a runner marks every test after a refused one.

    [Test]
    procedure A1() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'None', 'l'), 'NoNo ok own/10 other/200 --'); end;

    [Test]
    procedure A3() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'Load', 'nl'), 'x YesYes ok own/10 other/200 --'); end;

    [Test]
    procedure A4_Unchanged() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'LoadUsed', 'n'), 'x Yes own/10 other/200 --'); end;

    [Test]
    procedure A4_Gone() begin Equal(Cell('Id', 'Gone', 'Assign', 'LoadUsed', 'n'), 'x No - other/200 --'); end;

    [Test]
    procedure A4_OtherCo() begin Equal(Cell('Id', 'OtherCo', 'Assign', 'LoadUsed', 'n'), 'x InconsistentRead($systemId|Name) own/10 other/200 --'); end;

    [Test]
    procedure A5_Unchanged() begin Equal(Cell('Id', 'Unchanged', 'Assign', 'LoadBoth', 'na'), 'x 10 ok own/10 other/200 --'); end;

    [Test]
    procedure A5_Gone() begin Equal(Cell('Id', 'Gone', 'Assign', 'LoadBoth', 'n'), 'x JustInTimeFieldLoad(Name, Amount) - other/200 --'); end;

    [Test]
    procedure A5_OtherCo() begin Equal(Cell('Id', 'OtherCo', 'Assign', 'LoadBoth', 'n'), 'x InconsistentRead($systemId|Name, Amount) own/10 other/200 --'); end;

    [Test]
    procedure B2() begin Equal(Cell('Id', 'Unchanged', 'Validate', 'Load', 'n'), 'y ok own/10 other/200 --'); end;

    [Test]
    procedure B3_Load() begin Equal(Cell('Id', 'Gone', 'Validate', 'Load', ''), 'ok - other/200 --'); end;

    [Test]
    procedure Blob_OtherId_Rename() begin Equal(Cell('NameAmount', 'OtherId', '', 'Rename', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Blob_Modified_Rename() begin Equal(Cell('NameAmount', 'Modified', '', 'Rename', ''), 'DB:RecordChanged own/77 other/200 --'); end;

    [Test]
    procedure Whole_OtherId_Rename() begin Equal(Cell('All', 'OtherId', '', 'Rename', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_OtherCo_Rename() begin Equal(Cell('All', 'OtherCo', '', 'Rename', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure Whole_Modified_Rename() begin Equal(Cell('All', 'Modified', '', 'Rename', ''), 'DB:RecordChanged own/77 other/200 --'); end;

    [Test]
    procedure Rename_Statement() begin Equal(Cell('All', 'OtherId', '', 'RenameStatement', ''), 'DB:RecordChanged own/10 other/200 --'); end;

    [Test]
    procedure G10() begin Equal(AfterNext('Load'), '2YesNo'); end;

    // The answer is the reads, the result with the error's code and quoted parts, and the
    // rows of both companies.
    local procedure Cell(Load: Text; State: Text; Prep: Text; CallName: Text; ReadList: Text): Text
    var
        Row: Record "NLL Assign Row";
        Reads: Text;
        Result: Text;
        Rows: Text;
    begin
        CleanUp();
        // 'AllOlder': the other company's row is the older one.
        if Load = 'AllOlder' then
            InsertRow(OtherCo, 'own', 10);
        InsertRow('', 'own', 10);
        if Load <> 'AllOlder' then
            InsertRow(OtherCo, 'other', 200);
        case Load of
            'Id': Row.SetLoadFields(Id);
            'NameAmount': Row.SetLoadFields(Name, Amount);
        end;
        Row.Get(1);
        case Prep of
            'Assign': Row.Name := 'x';
            'Validate': Row.Validate(Name, 'y');
        end;
        ChangeState(Row, State);
        Commit();
        ClearLastError();
        asserterror begin
            Result := Call(Row, CallName);
            Reads := ReadAfter(Row, ReadList);
            Rows := AllRows();
            Error('cell done');
        end;
        if GetLastErrorText() <> 'cell done' then begin
            Result := GetLastErrorCode();
            if Result in ['InconsistentRead', 'JustInTimeFieldLoad'] then
                Result += '(' + Quoted(GetLastErrorText()) + ')';
            Reads := ReadAfter(Row, ReadList);
            Rows := AllRows();
        end;
        exit(Reads + Result + ' ' + Rows);
    end;

    // G9 and G10: what Next loads after a call on the row before it.
    local procedure AfterNext(CallName: Text): Text
    var
        Row: Record "NLL Assign Row";
    begin
        CleanUp();
        InsertRow('', 'own', 10);
        Row.Get(1);
        Row.Id := 2;
        Row.Insert();
        Clear(Row);
        Row.SetLoadFields(Id);
        Row.FindSet();
        if CallName = 'Load' then
            Row.LoadFields(Name)
        else
            Row.Validate(Name, 'y');
        Row.Next();
        exit(Format(Row.Id) + Format(Row.AreFieldsLoaded(Name)) + Format(Row.AreFieldsLoaded(Amount)));
    end;

    local procedure CleanUp()
    var
        Row: Record "NLL Assign Row";
    begin
        Row.DeleteAll();
        Row.ChangeCompany(OtherCo);
        Row.DeleteAll();
    end;

    local procedure Equal(Got: Text; Want: Text)
    begin
        if Got <> Want then
            Error('got %1, expected %2', Got, Want);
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

    local procedure ChangeState(var Row: Record "NLL Assign Row"; State: Text)
    var
        Changer: Record "NLL Assign Row";
    begin
        case State of
            'Gone', 'OtherId':
                begin
                    Changer.Get(1);
                    Changer.Delete();
                    if State = 'OtherId' then
                        InsertRow('', 'own', 10);
                end;
            'Modified':
                begin
                    Changer.Get(1);
                    Changer.Amount := 77;
                    Changer.Modify();
                end;
            'OtherCo': Row.ChangeCompany(OtherCo);
        end;
    end;

    local procedure Call(var Row: Record "NLL Assign Row"; CallName: Text): Text
    begin
        case CallName of
            'Load': Row.LoadFields(Name);
            'LoadUsed': exit(Format(Row.LoadFields(Name)));
            'LoadBoth': Row.LoadFields(Name, Amount);
            'Validate': Row.Validate(Name, 'y');
            'Delete': exit(Format(Row.Delete()));
            'DeleteStatement': Row.Delete();
            'RenameStatement': Row.Rename(9);
            'Rename': exit(Format(Row.Rename(9)));
            'Modify':
                begin
                    Row.Amount := 55;
                    exit(Format(Row.Modify()));
                end;
        end;
        exit('ok');
    end;

    local procedure ReadAfter(var Row: Record "NLL Assign Row"; ReadList: Text) Value: Text
    begin
        if ReadList.Contains('n') then
            Value += Row.Name + ' ';
        if ReadList.Contains('a') then
            Value += Format(Row.Amount) + ' ';
        if ReadList.Contains('l') then
            Value += Format(Row.AreFieldsLoaded(Name)) + Format(Row.AreFieldsLoaded(Amount)) + ' ';
    end;

    local procedure AllRows(): Text begin exit(Describe('', 1) + ' ' + Describe(OtherCo, 1) + ' ' + Describe('', 9) + Describe(OtherCo, 9)); end;

    local procedure Describe(InCompany: Text; Id: Integer): Text
    var
        Row: Record "NLL Assign Row";
    begin
        if InCompany <> '' then
            Row.ChangeCompany(InCompany);
        if not Row.Get(Id) then
            exit('-');
        exit(Row.Name + '/' + Format(Row.Amount));
    end;

    local procedure InsertRow(InCompany: Text; Name: Text; Amount: Integer)
    var
        Row: Record "NLL Assign Row";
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
