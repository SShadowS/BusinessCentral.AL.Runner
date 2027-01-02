codeunit 50102 "LB Tests"
{
    Subtype = Test;

    [Test]
    procedure Login_LeavesNoRow()
    var
        Row: Record "LB Row";
    begin
        if not Row.IsEmpty() then
            Error('a row');
    end;

    [Test]
    procedure Variant_TypeTests()
    var
        Row: Record "LB Row";
        V: Variant;
        T: Text;
    begin
        V := 1;
        Same(Kinds(V), 'integer ');
        V := 1.5;
        Same(Kinds(V), 'decimal ');
        T := 'a';
        V := T;
        Same(Kinds(V), 'text ');
        V := true;
        Same(Kinds(V), 'boolean ');
        Row.Kind := Row.Kind::B;
        V := Row.Kind;
        Same(Kinds(V), 'option ');
        V := Today();
        Same(Kinds(V), 'date ');
        V := Row;
        Same(Kinds(V), 'record ');
    end;

    [Test]
    procedure CallStackText_CopiedWhole()
    var
        From: Record "LB Row";
        Into: Record "LB Row";
        Text: Text;
        Read: Text;
        InS: InStream;
        OutS: OutStream;
    begin
        Text := CallStack();
        From.Content.CreateOutStream(OutS, TextEncoding::UTF8);
        OutS.WriteText(Text);
        From.Content.CreateInStream(InS, TextEncoding::UTF8);
        Into.Content.CreateOutStream(OutS, TextEncoding::UTF8);
        CopyStream(OutS, InS);
        Into.Content.CreateInStream(InS, TextEncoding::UTF8);
        InS.ReadText(Read);
        if (Read = '') or (StrPos(Text, Read) <> 1) then
            Error('the copy reads other text');
    end;

    [Test]
    procedure PlainText_CopiedWhole()
    var
        From: Record "LB Row";
        Into: Record "LB Row";
        Read: Text;
        InS: InStream;
        OutS: OutStream;
    begin
        From.Content.CreateOutStream(OutS, TextEncoding::UTF8);
        OutS.WriteText('plain text, no call stack');
        From.Content.CreateInStream(InS, TextEncoding::UTF8);
        Into.Content.CreateOutStream(OutS, TextEncoding::UTF8);
        CopyStream(OutS, InS);
        Into.Content.CreateInStream(InS, TextEncoding::UTF8);
        InS.ReadText(Read);
        Same(Read, 'plain text, no call stack');
    end;

    local procedure CallStack(): Text
    begin
        asserterror Error('stack');
        exit(GetLastErrorCallStack());
    end;

    local procedure Kinds(V: Variant) Found: Text
    begin
        if V.IsInteger() then
            Found += 'integer ';
        if V.IsDecimal() then
            Found += 'decimal ';
        if V.IsText() then
            Found += 'text ';
        if V.IsCode() then
            Found += 'code ';
        if V.IsBoolean() then
            Found += 'boolean ';
        if V.IsOption() then
            Found += 'option ';
        if V.IsDate() then
            Found += 'date ';
        if V.IsRecord() then
            Found += 'record ';
    end;

    local procedure Same(Actual: Text; Expected: Text)
    begin
        if Actual <> Expected then
            Error('%1 is not %2', Actual, Expected);
    end;
}
