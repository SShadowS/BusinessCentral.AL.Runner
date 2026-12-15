InsertQueueOtherSends => {
    id: "insert-queue-other-sends",
    assumed: "Two more statements send the rows that wait in a table's insert queue (al-vm records/insert_buffer.rs): a read of the SystemRowVersion of a Record variable that holds a waiting row, the Insert's own or a copy of it, sends the rows of that table and company; and a statement-form Insert of AL code in one company sends the rows that wait for another company, of any table, as a Get of a table sends the table's rows of another company. The count of five of the sent queue starts again, and a page background task's worker sees the sent rows. While an Insert error is deferred nothing of this happens, as before. Any other read or write of a table leaves the rows that wait for another company.",
    tests: "Corpus PR 1831 (merged 2026-12-02, not pinned yet), tests/al-language/session-system/row-version-writes/RowVersionBulkFlush.al, the same on BC 27.5, 28.5 and 29.0: its BufferRead, CopyOfBuffer and Companies cells.",
    probe: "RowVersionBulkFlush.al of corpus PR 1831 (merged), not yet pinned: :24-27 (the buffer and a copy of it), :32-37 (the companies) and :49-52 (a duplicate that waits raises at an Insert or a Get in the other company, which this entry does not serve). Still to measure: a FieldRef.Value of SystemRowVersion, another read or write in the other company, an Insert there whose result is used, three or more companies.",
    awaiting: Awaiting {
        issues: &[10598],
        cases: &[r#"corpus-pr1831:"RBF Bulk Flush Shapes""#],
        since: "2026-12-02",
    },
}
