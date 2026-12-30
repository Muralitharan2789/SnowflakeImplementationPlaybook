"""Lesson 5: read a PDF and an HTML page with ordinary Python tools.

Runs on your own computer. It does not connect to Snowflake and costs nothing.

    pip install pypdf beautifulsoup4
    python python/05_read_documents.py
"""
from pathlib import Path

from bs4 import BeautifulSoup
from pypdf import PdfReader

DOCS = Path(__file__).resolve().parent.parent / "sample_data" / "docs"


def read_pdf(path):
    """Return the text layer of a PDF. A scanned PDF has no text layer, so this returns nothing."""
    return "\n".join(page.extract_text() or "" for page in PdfReader(path).pages)


def read_html(path):
    """Return only the main article, without menus, cookie banners and footers."""
    soup = BeautifulSoup(path.read_text(encoding="utf-8"), "html.parser")
    main = soup.find("main") or soup.body
    return main.get_text("\n", strip=True)


if __name__ == "__main__":
    pdf_text = read_pdf(DOCS / "returns_policy.pdf")
    print("=== PDF ===")
    print(pdf_text[:900])
    print("\nLook at the table above: the rows are there, but the column borders are gone.\n")

    html_path = DOCS / "help_error_codes.html"
    everything = BeautifulSoup(html_path.read_text(encoding="utf-8"), "html.parser").get_text(" ", strip=True)
    article = read_html(html_path)
    print("=== HTML ===")
    print(f"Whole page: {len(everything)} characters. Article only: {len(article)} characters.")
    print(article[:400])

    print("\n=== IMAGE ===")
    print("warranty_card.png is a picture. These tools cannot read it; you need OCR (see the SQL file).")
