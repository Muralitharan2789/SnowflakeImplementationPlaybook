# Lesson 5: Choose and read documents

**You will build:** a table with clean text from a PDF, three web pages and a scanned picture.
**Files:** [05-read-documents.sql](05-read-documents.sql), [05_read_documents.py](../python/05_read_documents.py)
**Time:** about 35 minutes · **Edition:** any

## Why

In Lesson 2 the model could not answer a question about returns until we pasted in the rule. BrewNest
has many rules, in many files. We need a system that finds the right part and pastes it in for us. That
system is **RAG**, and it starts with reading the files.

## See it

```
 PREPARE (once per document)
   files --> read text --> clean --> cut into chunks --> make searchable
             Lesson 5      Lesson 6    Lesson 6           Lessons 7, 8

 ANSWER (once per question)
   question --> search --> best chunks + question --> model --> answer with source
                Lesson 8   Lesson 9                             Lesson 10
```

### Choose documents before you read them

Bad documents give bad answers, and a better model cannot repair that. Ask five questions:

1. **Is it correct and current?** Keep one version of each rule.
2. **Does it answer real questions?** Look at your tickets, not at your file server.
3. **Who may read it?** Do not mix internal notes with public help.
4. **Are you allowed to use it?** Check the licence (Lesson 20).
5. **Who will update it?** A document with no owner becomes wrong.

### When not to use RAG

| Question | Better tool |
|---|---|
| "Where is my order O-5004?" | A database lookup (Lesson 12) |
| "How many machines did we sell in May?" | SQL, or text-to-SQL (Lesson 11) |
| "Write this in a friendlier way" | The model alone |
| One short document that never changes | Paste it into the prompt |

### Three kinds of file

| File | Problem | Python tool | Snowflake tool |
|---|---|---|---|
| PDF with text | Tables fall apart | `pypdf` | `AI_PARSE_DOCUMENT` |
| Web page | Menus, cookie banners, footers | `BeautifulSoup` | `AI_PARSE_DOCUMENT` |
| Scan or photo | There is no text at all | An OCR tool such as Tesseract | `AI_PARSE_DOCUMENT` |

Use Python when you need full control over simple files. Use `AI_PARSE_DOCUMENT` when files are mixed,
scanned, or full of tables.

## Build it

1. **Optional, on your computer:** run the Python file. It shows what simple tools lose.
   ```
   pip install pypdf beautifulsoup4
   python python/05_read_documents.py
   ```
2. In [05-read-documents.sql](05-read-documents.sql), run **STEP 1** and upload the five files from
   [sample_data/docs](../sample_data/docs/). **Do not upload `unsafe_docs`.** Those are for Lesson 20.
3. Run **STEP 2** and compare `OCR` with `LAYOUT`.
4. Run **STEP 3** to read everything into `PARSED_DOCS`.

## Check it

- `PARSED_DOCS` has 5 rows.
- The scanned warranty card contains the words "24 months".

## Common mistakes

| You see | Why | Fix |
|---|---|---|
| 0 files in the stage | The file list is old | `ALTER STAGE DOC_STAGE REFRESH;` |
| The table in the PDF is mixed up | You used `OCR` | Use `LAYOUT` |
| A high bill for reading | The same files are read each night | Save the text, as in STEP 3 |

## Quiz

1. A customer asks "Did you receive my parcel?". Is RAG the right tool?
2. You have the 2023 and the 2026 returns policy. Which one do you load?

<details><summary>Answers</summary>

1. No. The answer is in the orders table and is different for each customer.
2. Only the 2026 version. With both, the search can return the old rule. You will see it in Lesson 20.
</details>

**Next:** [Lesson 6: Clean and chunk](06-clean-and-chunk.md)
