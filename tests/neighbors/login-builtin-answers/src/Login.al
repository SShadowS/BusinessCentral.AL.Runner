table 50100 "LB Row"
{
    fields
    {
        field(1; "No."; Integer) { }
        field(2; Name; Text[50]) { }
        field(3; Kind; Option) { OptionMembers = A,B; }
        field(4; Content; Blob) { }
    }

    keys
    {
        key(PK; "No.") { }
    }
}

// A login of the partner app that calls builtins of many classes. A wrong answer stops every test.
codeunit 50101 "LB Login"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Company Triggers", 'OnCompanyOpenCompleted', '', false, false)]
    local procedure OnOpen()
    var
        Row: Record "LB Row";
        List: List of [Text];
        V: Variant;
        N: Integer;
    begin
        if not Evaluate(N, '42') then
            Error('no number');
        V := N;
        List.Add(Format(V.IsInteger()));
        List.Add(Format(V.IsText()));
        if Row.IsEmpty() and (List.Get(1) <> List.Get(2)) and (Row.FieldCaption(Name) = 'Name') then
            exit;
        Error('the login reads other answers');
    end;
}
