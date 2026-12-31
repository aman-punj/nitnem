#!/usr/bin/env python3
"""Check Sikh calendar dates against SGPC's official Nanakshahi PDF calendar.

Pure Python (3.9+, stdlib + pypdf only). No AI services, no API keys, no Firebase.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import re
import sys
import tempfile
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from html.parser import HTMLParser
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

try:
    from pypdf import PdfReader
except ImportError as exc:  # pragma: no cover
    raise SystemExit("pypdf is required. Install scripts/calendar/requirements.txt") from exc

SCHEMA_VERSION = 1
ALLOWED_HOSTS = frozenset({"sgpc.net", "www.sgpc.net"})
SGPC_PAGES = (
    "https://sgpc.net/",
    "https://sgpc.net/nanakshahi-calendar-3/",
)
USER_AGENT = "Mozilla/5.0 (compatible; CalendarCheck/1.0)"
EXPIRY_WARNING_DAYS = 45
MAX_CANDIDATE_PDFS = 12
MAX_OTHER_NEWER_PDFS = 10
MAX_PDF_BYTES = 50 * 1024 * 1024
MAX_ISSUE_BODY_CHARS = 60_000
MAX_AI_TEXT_CHARS = 15_000
ALLOWED_EVENT_TYPES = frozenset(
    {"gurpurab", "shaheedi", "sangrand", "puranmashi", "masya", "bhagat", "historic"}
)
CALENDAR_KEYWORDS = (
    "calender",
    "calendar",
    "calander",
    "calandar",
    "kalendar",
    "nanakshahi",
    "ਕੈਲੰਡਰ",
    "ਕਲੰਡਰ",
    "ਨਾਨਕਸ਼ਾਹੀ",
)
JANTRI_KEYWORDS = ("jantri", "ਜੰਤਰੀ")
SAMVAT_FILE_RE = re.compile(r"(?<!\d)(5\d{2}|6\d{2})(?!\d)")

STATUS_NO_CHANGES = "No changes"
STATUS_CALENDAR_ENDS_SOON = "Calendar ends soon"
STATUS_DATES_CHANGED = "Dates changed"
STATUS_NEW_CALENDAR = "New calendar ready"
STATUS_COULD_NOT_CHECK = "Could not check"

LEGACY_MAP: Dict[str, str] = {
    "A": "ਅ",
    "B": "ਭ",
    "C": "ਛ",
    "D": "ਧ",
    "E": "ਓ",
    "F": "ਢ",
    "G": "ਘ",
    "H": "\u0A4Dਹ",
    "I": "ੀ",
    "J": "ਝ",
    "K": "ਖ",
    "L": "ਲ਼",
    "M": "\u0A70",  # tippi
    "N": "\u0A02",  # bindi
    "O": "ੌ",
    "P": "ਫ",
    "Q": "ਥ",
    "R": "\u0A4Dਰ",
    "S": "ਸ਼",
    "T": "ਠ",
    "U": "ੂ",
    "V": "ੜ",
    "W": "ਾਂ",
    "X": "ਯ",
    "Y": "ੈ",
    "Z": "ਜ਼",
    "^": "ਖ਼",
    "&": "ਫ਼",
    "`": "\u0A71",  # addak
    "~": "\u0A71",
    "a": "ੳ",
    "b": "ਬ",
    "c": "ਚ",
    "d": "ਦ",
    "e": "ੲ",
    "f": "ਡ",
    "g": "ਗ",
    "h": "ਹ",
    "i": "ਿ",  # pre-base sihari; reordered in legacy_to_unicode
    "j": "ਜ",
    "k": "ਕ",
    "l": "ਲ",
    "m": "ਮ",
    "n": "ਨ",
    "o": "ੋ",
    "p": "ਪ",
    "q": "ਤ",
    "r": "ਰ",
    "s": "ਸ",
    "t": "ਟ",
    "u": "ੁ",
    "v": "ਵ",
    "w": "ਾ",
    "x": "ਣ",
    "y": "ੇ",
    "z": "ਜ਼",
}

NANAKSHAHI_MONTHS: Dict[str, Tuple[int, str, str]] = {
    "cyq": (1, "chet", "ਚੇਤ"),
    "vYswK": (2, "vaisakh", "ਵੈਸਾਖ"),
    "jyT": (3, "jeth", "ਜੇਠ"),
    "hwV": (4, "harh", "ਹਾੜ"),
    "swvx": (5, "sawan", "ਸਾਵਣ"),
    "BwdoN": (6, "bhadon", "ਭਾਦੋਂ"),
    "A`sU": (7, "assu", "ਅੱਸੂ"),
    "k`qk": (8, "kattak", "ਕੱਤਕ"),
    "m`Gr": (9, "maghar", "ਮੱਘਰ"),
    "poh": (10, "poh", "ਪੋਹ"),
    "mwG": (11, "magh", "ਮਾਘ"),
    "P`gx": (12, "phagan", "ਫੱਗਣ"),
}

GREG_MONTHS: Dict[str, int] = {
    "jnvrI": 1,
    "PrvrI": 2,
    "mwrc": 3,
    "ApRYl": 4,
    "meI": 5,
    "jUn": 6,
    "julweI": 7,
    "Agsq": 8,
    "sqMbr": 9,
    "AkqUbr": 10,
    "nvMbr": 11,
    "dsMbr": 12,
}

# Python datetime.date.weekday(): Monday=0 ... Sunday=6
WEEKDAY_LEGACY: Dict[str, int] = {
    "AYq": 6,
    "som": 0,
    "mMgl": 1,
    "bu`D": 2,
    "vIr": 3,
    "Su`kr": 4,
    "Sin`cr": 5,
}

GURMUKHI_DIGITS = str.maketrans("੦੧੨੩੪੫੬੭੮੯", "0123456789")
ASCII_TO_GURMUKHI = str.maketrans("0123456789", "੦੧੨੩੪੫੬੭੮੯")
ANNIVERSARY_RE = re.compile(r"\(\s*(\d+)\s*ਸਾਲਾ\s*\)")

MONTH_ABBR = (
    "",
    "jan",
    "feb",
    "mar",
    "apr",
    "may",
    "jun",
    "jul",
    "aug",
    "sep",
    "oct",
    "nov",
    "dec",
)
LEGEND_TOKENS = frozenset(
    {"gurpurb", "ieiqhwsk idhwVy", "Bgq swihbwn dy idhwVy", "srkwrI Cu`tIAW"}
)
MONTH_END_RE = re.compile(
    r"\s+(\d{1,2})(?:\s*-\s*(\d{1,2}))?\s+("
    + "|".join(re.escape(m) for m in NANAKSHAHI_MONTHS)
    + r")\s*$"
)
GREG_DATE_RE = re.compile(r"^(\d{1,2})\s+([A-Za-z`]+)$")
TITHI_15_RE = re.compile(r"(vdI|sudI)\s+(?:14\s*-\s*)?15\b")


class LowConfidenceError(RuntimeError):
    """Raised when the SGPC PDF layout cannot be parsed reliably."""

    def __init__(
        self,
        message: str,
        *,
        extracted_text: str = "",
        pdf_unreadable: bool = False,
    ) -> None:
        super().__init__(message)
        self.extracted_text = extracted_text
        self.pdf_unreadable = pdf_unreadable


@dataclass(frozen=True)
class TextItem:
    x: float
    y: float
    font_size: float
    text: str


@dataclass(frozen=True)
class GridDay:
    nanakshahi_month: str
    nanakshahi_day: int
    gregorian_date: datetime.date
    tithis: Tuple[str, ...]


@dataclass(frozen=True)
class RawListEvent:
    nanakshahi_month: str
    day_start: int
    day_end: int
    legacy_title: str
    unicode_title: str


@dataclass(frozen=True)
class ParsedCalendar:
    samvat: int
    year_start: int
    year_end: int
    valid_to: datetime.date
    month_days: Dict[str, Dict[int, GridDay]]
    sangrands: List[Tuple[str, datetime.date]]
    masyas: List[datetime.date]
    puranmashis: List[datetime.date]
    events: List[RawListEvent]
    weekday_checks: int


@dataclass(frozen=True)
class NameEntry:
    key: str
    id_base: str
    title_en: str
    title_pa: str
    event_type: str
    notify: bool


@dataclass(frozen=True)
class NamesTable:
    entries: Dict[str, NameEntry]
    excluded: frozenset


def legacy_to_unicode(text: str) -> str:
    """Convert AnmolLipi / GurbaniAkhar legacy Gurmukhi text to Unicode."""
    out: List[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        two = text[i : i + 2]
        if two == "AW":
            out.append("ਆਂ")
            i += 2
            continue
        if two == "Aw":
            out.append("ਆ")
            i += 2
            continue
        if two == "AY":
            out.append("ਐ")
            i += 2
            continue
        if two == "AO":
            out.append("ਔ")
            i += 2
            continue
        if two == "ie":
            out.append("ਇ")
            i += 2
            continue
        if two == "eI":
            out.append("ਈ")
            i += 2
            continue
        if two == "ey":
            out.append("ਏ")
            i += 2
            continue
        if two == "au":
            out.append("ਉ")
            i += 2
            continue
        if two == "aU":
            out.append("ਊ")
            i += 2
            continue
        if ch == "i" and i + 1 < n and text[i + 1] in LEGACY_MAP:
            nxt = LEGACY_MAP[text[i + 1]]
            if i + 2 < n and text[i + 2] in ("R", "H"):
                out.append(nxt)
                out.append(LEGACY_MAP[text[i + 2]])
                out.append("ਿ")
                i += 3
            else:
                out.append(nxt)
                out.append("ਿ")
                i += 2
            continue
        out.append(LEGACY_MAP.get(ch, ch))
        i += 1
    normalized = unicodedata.normalize("NFC", "".join(out))
    return re.sub(r"\s+", " ", normalized).strip()


def normalize_key(pa: str) -> str:
    """Normalize a Unicode Gurmukhi event name for stable matching across years."""
    s = unicodedata.normalize("NFC", pa).translate(GURMUKHI_DIGITS)
    s = re.sub(r"(ਸੰਮਤ\s+ਨਾਨਕਸ਼ਾਹੀ)\s+\d+", r"\1", s)
    s = ANNIVERSARY_RE.sub("", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def extract_anniversary_count(pa: str) -> Optional[str]:
    """Return the ASCII anniversary count from e.g. '(650 ਸਾਲਾ)' or '(੬੫੦ ਸਾਲਾ)'."""
    m = ANNIVERSARY_RE.search(pa.translate(GURMUKHI_DIGITS))
    return m.group(1) if m else None


def format_days_left(days_left: int) -> str:
    """Return human-readable wording for days remaining until validTo (inclusive)."""
    if days_left > 1:
        return f"{days_left} days left"
    if days_left == 1:
        return "1 day left"
    if days_left == 0:
        return "last day today"
    ago = abs(days_left)
    return f"ended {ago} day ago" if ago == 1 else f"ended {ago} days ago"


def make_code_fence(content: str, min_len: int = 3) -> str:
    """Return a backtick fence strictly longer than any run of backticks in content."""
    longest = max((len(m.group(0)) for m in re.finditer(r"`+", content)), default=0)
    return "`" * max(min_len, longest + 1)


def is_allowed_sgpc_url(url: str) -> bool:
    """Allow only http(s) URLs hosted on sgpc.net or www.sgpc.net."""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in ("https", "http"):
        return False
    host = (parsed.hostname or "").lower()
    return host in ALLOWED_HOSTS


class _SgpcRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not is_allowed_sgpc_url(newurl):
            raise urllib.error.URLError(f"Refusing redirect outside sgpc.net: {newurl}")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch_url(url: str, timeout: int = 30, retries: int = 3, max_bytes: int = MAX_PDF_BYTES) -> bytes:
    """Fetch a URL from sgpc.net/www.sgpc.net with timeouts, retries, and generic User-Agent."""
    if not is_allowed_sgpc_url(url):
        raise ValueError(f"Refusing non-sgpc.net URL: {url}")
    opener = urllib.request.build_opener(_SgpcRedirectHandler())
    last_err: Optional[Exception] = None
    for attempt in range(1, retries + 1):
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT}, method="GET")
        try:
            with opener.open(req, timeout=timeout) as resp:
                final_url = resp.geturl()
                if not is_allowed_sgpc_url(final_url):
                    raise ValueError(f"Redirected outside sgpc.net: {final_url}")
                data = resp.read(max_bytes + 1)
                if len(data) > max_bytes:
                    raise ValueError(f"Response exceeded {max_bytes} bytes: {url}")
                return data
        except (urllib.error.URLError, TimeoutError, OSError, ValueError) as exc:
            last_err = exc
            if attempt < retries:
                time.sleep(min(2 * attempt, 5))
    raise RuntimeError(f"Failed to fetch {url} after {retries} attempts: {last_err}")


class _AnchorParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.links: List[Tuple[str, str]] = []
        self._href: Optional[str] = None
        self._text: List[str] = []

    def handle_starttag(self, tag: str, attrs: Sequence[Tuple[str, Optional[str]]]) -> None:
        if tag.lower() == "a":
            attr_map = dict(attrs)
            self._href = attr_map.get("href")
            self._text = []

    def handle_data(self, data: str) -> None:
        if self._href is not None:
            self._text.append(data)

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() == "a" and self._href is not None:
            self.links.append((self._href.strip(), " ".join(self._text).strip()))
            self._href = None
            self._text = []


def _upload_year_month(url: str) -> Tuple[int, int]:
    decoded = urllib.parse.unquote(urllib.parse.urlparse(url).path).lower()
    m_path = re.search(r"/(20\d{2})/(\d{2})/", decoded)
    if m_path:
        return int(m_path.group(1)), int(m_path.group(2))
    return (0, 0)


def _link_sort_key(url: str) -> Tuple[int, int, int, int, str]:
    """Sort by upload path (year, month) first, then year/samvat in the file name."""
    decoded = unicodedata.normalize("NFC", urllib.parse.unquote(urllib.parse.urlparse(url).path))
    path_year, path_month = _upload_year_month(url)
    name_lower = Path(decoded).name.lower()
    m_year = re.search(r"(20\d{2})", name_lower)
    file_year = int(m_year.group(1)) if m_year else 0
    m_samvat = SAMVAT_FILE_RE.search(name_lower)
    samvat_hint = int(m_samvat.group(1)) if m_samvat else 0
    return (path_year, path_month, file_year, samvat_hint, url)


def classify_sgpc_pdf_links_detailed(
    html: str, base_url: str
) -> Tuple[List[str], List[str], List[str]]:
    """Classify sgpc.net PDF links into (strong_calendar, weak_samvat_only, other_non_jantri)."""
    parser = _AnchorParser()
    parser.feed(html)
    seen_strong = set()
    seen_weak = set()
    seen_other = set()
    strong: List[str] = []
    weak: List[str] = []
    other_pdfs: List[str] = []
    for href, anchor_text in parser.links:
        if not href:
            continue
        abs_url = urllib.parse.urljoin(base_url, href)
        abs_url = urllib.parse.urldefrag(abs_url)[0]
        if not is_allowed_sgpc_url(abs_url):
            continue
        decoded_path = unicodedata.normalize(
            "NFC", urllib.parse.unquote(urllib.parse.urlparse(abs_url).path)
        )
        path_lower = decoded_path.lower()
        if not path_lower.endswith(".pdf"):
            continue
        anchor_nfc = unicodedata.normalize("NFC", anchor_text).lower()
        combined = f"{path_lower} {anchor_nfc}"
        if any(tok in combined for tok in JANTRI_KEYWORDS):
            continue
        file_name_lower = Path(decoded_path).name.lower()
        if any(tok in combined for tok in CALENDAR_KEYWORDS):
            if abs_url not in seen_strong:
                seen_strong.add(abs_url)
                strong.append(abs_url)
        elif SAMVAT_FILE_RE.search(file_name_lower):
            if abs_url not in seen_strong and abs_url not in seen_weak:
                seen_weak.add(abs_url)
                weak.append(abs_url)
        else:
            if abs_url not in seen_strong and abs_url not in seen_weak and abs_url not in seen_other:
                seen_other.add(abs_url)
                other_pdfs.append(abs_url)
    strong.sort(key=_link_sort_key, reverse=True)
    weak.sort(key=_link_sort_key, reverse=True)
    other_pdfs.sort(key=_link_sort_key, reverse=True)
    return strong, weak, other_pdfs


def classify_sgpc_pdf_links(html: str, base_url: str) -> Tuple[List[str], List[str]]:
    """Classify sgpc.net PDF links into (calendar_candidates, other_non_jantri_pdfs)."""
    strong, weak, other_pdfs = classify_sgpc_pdf_links_detailed(html, base_url)
    candidates = strong + weak
    candidates.sort(key=_link_sort_key, reverse=True)
    return candidates, other_pdfs


def extract_calendar_pdf_links(html: str, base_url: str) -> List[str]:
    """Extract sgpc.net calendar PDF links, ignoring Jantri files, newest first."""
    candidates, _ = classify_sgpc_pdf_links(html, base_url)
    return candidates


def extract_best_effort_text(pdf_path: Path, max_chars: int = MAX_AI_TEXT_CHARS) -> str:
    """Extract as much plain text as possible from a PDF, capped at max_chars."""
    try:
        reader = PdfReader(str(pdf_path))
        chunks: List[str] = []
        total = 0
        for idx, page in enumerate(reader.pages, 1):
            text = (page.extract_text() or "").strip()
            if not text:
                continue
            chunk = f"--- Page {idx} ---\n{text}"
            chunks.append(chunk)
            total += len(chunk) + 2
            if total >= max_chars:
                break
        joined = "\n\n".join(chunks)
        if len(joined) > max_chars:
            return joined[:max_chars].rstrip() + "\n\n[Truncated]"
        return joined
    except Exception:
        return ""


def extract_pdf_text_items(page) -> List[TextItem]:
    """Extract positioned text items from a pypdf page using its CTM and text matrix."""
    items: List[TextItem] = []

    def visitor(text: str, cm, tm, _font_dict, font_size: float) -> None:
        cleaned = text.strip()
        if not cleaned:
            return
        x = cm[0] * tm[4] + cm[2] * tm[5] + cm[4]
        y = cm[1] * tm[4] + cm[3] * tm[5] + cm[5]
        items.append(TextItem(x=float(x), y=float(y), font_size=float(font_size), text=cleaned))

    page.extract_text(visitor_text=visitor)
    return items


def parse_samvat_and_years(items: Sequence[TextItem]) -> Tuple[int, int, int]:
    """Read Nanakshahi samvat and Gregorian year span from page header text."""
    header_text = " ".join(it.text for it in items if it.font_size >= 25)
    m_samvat = re.search(r"sMmq\s+(\d{3})", header_text)
    if not m_samvat:
        raise LowConfidenceError(
            "Could not find Nanakshahi samvat number inside PDF header.",
            pdf_unreadable=True,
        )
    samvat = int(m_samvat.group(1))
    if not (500 <= samvat <= 999):
        raise LowConfidenceError(
            f"Unreasonable samvat number inside PDF: {samvat}",
            pdf_unreadable=True,
        )

    m_years = re.search(r"(20\d{2})\s*-\s*(\d{2,4})", header_text)
    if not m_years:
        raise LowConfidenceError(
            "Could not find Gregorian year span (e.g. 2026-27) in PDF header.",
            pdf_unreadable=True,
        )
    year_start = int(m_years.group(1))
    end_raw = m_years.group(2)
    year_end = int(end_raw) if len(end_raw) == 4 else (year_start // 100) * 100 + int(end_raw)
    if year_end not in (year_start, year_start + 1):
        raise LowConfidenceError(
            f"Unexpected Gregorian year span in PDF: {year_start}-{year_end}",
            pdf_unreadable=True,
        )
    return samvat, year_start, year_end


def _find_weekday_columns(items: Sequence[TextItem]) -> Tuple[Dict[int, float], Dict[int, float], float]:
    headers = [it for it in items if it.text in WEEKDAY_LEGACY and it.font_size >= 18]
    if not headers:
        raise LowConfidenceError("Missing weekday column headers in PDF page.", pdf_unreadable=True)
    header_y = max(it.y for it in headers)
    row = [it for it in headers if abs(it.y - header_y) <= 10.0]
    row.sort(key=lambda it: it.x)
    if len(row) < 14:
        raise LowConfidenceError(
            f"Expected 14 weekday headers (2 grids), found {len(row)}.",
            pdf_unreadable=True,
        )
    deduped: List[TextItem] = []
    for it in row:
        if deduped and abs(deduped[-1].x - it.x) < 15 and deduped[-1].text == it.text:
            continue
        deduped.append(it)
    if len(deduped) != 14:
        raise LowConfidenceError(
            f"Expected 14 unique weekday headers, found {len(deduped)}.",
            pdf_unreadable=True,
        )
    left_cols = {WEEKDAY_LEGACY[it.text]: it.x for it in deduped[:7]}
    right_cols = {WEEKDAY_LEGACY[it.text]: it.x for it in deduped[7:]}
    if len(left_cols) != 7 or len(right_cols) != 7:
        raise LowConfidenceError(
            "Incomplete weekday set in one of the grid columns.",
            pdf_unreadable=True,
        )
    return left_cols, right_cols, header_y


def _resolve_greg_years(
    qitems: Sequence[TextItem], hdr_y: float, year_start: int, year_end: int
) -> Dict[int, int]:
    hdr_items = [it for it in qitems if abs(it.y - hdr_y) <= 12.0 and it.font_size >= 18]
    gm_items = sorted(
        {(round(it.x), it.text.rstrip("-")) for it in hdr_items if it.text.rstrip("-") in GREG_MONTHS}
    )
    yr_items = sorted(
        {
            (round(it.x), int(it.text))
            for it in hdr_items
            if it.text.isdigit() and 0 <= int(it.text) <= 99
        }
    )
    gmap: Dict[int, int] = {}
    for gx, gname in gm_items:
        candidates = [(abs(yx - gx), yval) for yx, yval in yr_items if yx >= gx]
        if candidates:
            yy = min(candidates)[1]
            year = 2000 + yy
            if year in (year_start, year_end):
                gmap[GREG_MONTHS[gname]] = year
    return gmap


def _parse_month_quadrant(
    qitems: Sequence[TextItem],
    cols: Dict[int, float],
    year_start: int,
    year_end: int,
) -> Tuple[str, Dict[int, GridDay], int]:
    month_candidates = [it for it in qitems if it.text in NANAKSHAHI_MONTHS and it.font_size >= 20]
    if len(month_candidates) != 1:
        names = [it.text for it in month_candidates]
        raise LowConfidenceError(
            f"Expected 1 Nanakshahi month label per quadrant, found {names}.",
            pdf_unreadable=True,
        )
    month_item = month_candidates[0]
    month_legacy = month_item.text
    hdr_y = month_item.y

    gmap = _resolve_greg_years(qitems, hdr_y, year_start, year_end)
    if not gmap:
        raise LowConfidenceError(
            f"Could not determine Gregorian year header for month {month_legacy}.",
            pdf_unreadable=True,
        )

    day_nums = [
        it
        for it in qitems
        if it.y < hdr_y - 15.0 and it.font_size >= 22.0 and it.text.isdigit() and 1 <= int(it.text) <= 32
    ]
    nums = sorted(int(it.text) for it in day_nums)
    if not (29 <= len(nums) <= 32):
        raise LowConfidenceError(
            f"Month {month_legacy} has {len(nums)} days (expected 29 to 32).",
            pdf_unreadable=True,
        )
    if nums != list(range(1, len(nums) + 1)):
        raise LowConfidenceError(
            f"Month {month_legacy} day numbers are not contiguous 1..{len(nums)}.",
            pdf_unreadable=True,
        )

    gdates: List[Tuple[float, float, int, int]] = []
    tithis: List[TextItem] = []
    for it in qitems:
        if it.y >= hdr_y - 15.0 or it.font_size >= 18.0:
            continue
        m = GREG_DATE_RE.match(it.text)
        if m and m.group(2) in GREG_MONTHS:
            gdates.append((it.x, it.y, int(m.group(1)), GREG_MONTHS[m.group(2)]))
        elif "vdI" in it.text or "sudI" in it.text:
            tithis.append(it)

    if len(gdates) != len(day_nums):
        raise LowConfidenceError(
            f"Month {month_legacy}: {len(day_nums)} day cells but {len(gdates)} Gregorian dates.",
            pdf_unreadable=True,
        )

    days: Dict[int, GridDay] = {}
    weekday_checks = 0
    for cell in day_nums:
        dn = int(cell.text)
        g_matches = [
            g for g in gdates if abs(g[0] - cell.x) < 28.0 and -28.0 < (g[1] - cell.y) < 3.0
        ]
        if len(g_matches) != 1:
            raise LowConfidenceError(
                f"Month {month_legacy} day {dn}: matched {len(g_matches)} Gregorian dates.",
                pdf_unreadable=True,
            )
        _, _, gd, gm = g_matches[0]
        if gm not in gmap:
            raise LowConfidenceError(
                f"Month {month_legacy} day {dn}: Gregorian month {gm} missing from quadrant header.",
                pdf_unreadable=True,
            )
        try:
            gdate = datetime.date(gmap[gm], gm, gd)
        except ValueError as exc:
            raise LowConfidenceError(
                f"Month {month_legacy} day {dn}: invalid Gregorian date {gmap[gm]}-{gm}-{gd}.",
                pdf_unreadable=True,
            ) from exc

        col_wd = min(cols.items(), key=lambda kv: abs(kv[1] - cell.x))[0]
        if gdate.weekday() != col_wd:
            raise LowConfidenceError(
                f"Weekday mismatch for {month_legacy} {dn} ({gdate.isoformat()}): "
                f"grid column {col_wd}, actual {gdate.weekday()}.",
                pdf_unreadable=True,
            )
        weekday_checks += 1

        t_matches = [
            t.text
            for t in sorted(tithis, key=lambda z: -z.y)
            if abs(t.x - cell.x) < 38.0 and -38.0 < (t.y - cell.y) < 3.0
        ]
        days[dn] = GridDay(
            nanakshahi_month=month_legacy,
            nanakshahi_day=dn,
            gregorian_date=gdate,
            tithis=tuple(t_matches),
        )
    return month_legacy, days, weekday_checks


def parse_right_column_events(
    items: Sequence[TextItem], x_min: float, y_max: float, y_min: float
) -> List[RawListEvent]:
    """Extract event list lines from the right column of a calendar page."""
    rc = [it for it in items if it.x >= x_min and y_min <= it.y < y_max]
    if not rc:
        return []
    rc.sort(key=lambda it: (-it.y, it.x))
    lines: List[Tuple[float, List[TextItem]]] = []
    for it in rc:
        if lines and abs(lines[-1][0] - it.y) <= 3.0:
            lines[-1][1].append(it)
        else:
            lines.append((it.y, [it]))

    events: List[RawListEvent] = []
    buf = ""
    for _, parts in lines:
        parts.sort(key=lambda it: it.x)
        line = re.sub(r"\s+", " ", " ".join(it.text for it in parts)).strip()
        if not line:
            continue
        full = f"{buf} {line}".strip() if buf else line
        m = MONTH_END_RE.search(full)
        if m:
            title = full[: m.start()].strip()
            day_start = int(m.group(1))
            day_end = int(m.group(2)) if m.group(2) else day_start
            month_legacy = m.group(3)
            if not title:
                raise LowConfidenceError(
                    f"Empty event title for {day_start} {month_legacy}.",
                    pdf_unreadable=True,
                )
            if day_end < day_start:
                raise LowConfidenceError(
                    f"Invalid day range {day_start}-{day_end} {month_legacy}.",
                    pdf_unreadable=True,
                )
            events.append(
                RawListEvent(
                    nanakshahi_month=month_legacy,
                    day_start=day_start,
                    day_end=day_end,
                    legacy_title=title,
                    unicode_title=legacy_to_unicode(title),
                )
            )
            buf = ""
        else:
            buf = full
    if buf:
        raise LowConfidenceError(
            f"Unmatched trailing text in event list: {buf!r}",
            pdf_unreadable=True,
        )
    return events


def parse_sgpc_pdf(pdf_path: Path) -> ParsedCalendar:
    """Parse an SGPC Nanakshahi calendar PDF with strict confidence checks."""
    try:
        return _parse_sgpc_pdf_inner(pdf_path)
    except LowConfidenceError as exc:
        if exc.pdf_unreadable and not exc.extracted_text:
            exc.extracted_text = extract_best_effort_text(pdf_path)
        raise


def _parse_sgpc_pdf_inner(pdf_path: Path) -> ParsedCalendar:
    try:
        reader = PdfReader(str(pdf_path))
    except Exception as exc:
        raise LowConfidenceError(
            f"Failed to read PDF {pdf_path}: {exc}",
            pdf_unreadable=True,
        ) from exc

    if len(reader.pages) < 3:
        raise LowConfidenceError(
            f"Expected at least 3 calendar pages in PDF, found {len(reader.pages)}.",
            pdf_unreadable=True,
        )

    samvat_seen: Optional[int] = None
    year_span: Optional[Tuple[int, int]] = None
    month_days: Dict[str, Dict[int, GridDay]] = {}
    all_events: List[RawListEvent] = []
    weekday_checks = 0

    for page_idx, page in enumerate(reader.pages, 1):
        items = extract_pdf_text_items(page)
        if not items:
            raise LowConfidenceError(
                f"Page {page_idx} contains no extractable text.",
                pdf_unreadable=True,
            )

        samvat, y_start, y_end = parse_samvat_and_years(items)
        if samvat_seen is None:
            samvat_seen = samvat
            year_span = (y_start, y_end)
        elif samvat != samvat_seen or (y_start, y_end) != year_span:
            raise LowConfidenceError(
                f"Inconsistent header samvat/year on page {page_idx}.",
                pdf_unreadable=True,
            )

        left_cols, right_cols, wd_header_y = _find_weekday_columns(items)
        mid_x = (max(left_cols.values()) + min(right_cols.values())) / 2.0
        right_grid_edge = max(right_cols.values()) + 45.0

        footer_items = [it for it in items if "pRkwSk:" in it.text]
        y_min = (max(it.y for it in footer_items) + 15.0) if footer_items else 0.0

        grid_month_labels = [
            it
            for it in items
            if it.text in NANAKSHAHI_MONTHS
            and it.font_size >= 20.0
            and it.x < right_grid_edge
            and y_min <= it.y < wd_header_y - 10.0
        ]
        if len(grid_month_labels) != 4:
            raise LowConfidenceError(
                f"Page {page_idx}: expected 4 month grids, found {len(grid_month_labels)}.",
                pdf_unreadable=True,
            )
        bottom_hdr_y = min(it.y for it in grid_month_labels)
        mid_y = bottom_hdr_y + 20.0

        quadrants = (
            (0.0, mid_x, mid_y, wd_header_y - 15.0, left_cols),
            (mid_x, right_grid_edge, mid_y, wd_header_y - 15.0, right_cols),
            (0.0, mid_x, y_min, mid_y, left_cols),
            (mid_x, right_grid_edge, y_min, mid_y, right_cols),
        )
        for xmin, xmax, ymin, ymax, cols in quadrants:
            qitems = [it for it in items if xmin <= it.x < xmax and ymin <= it.y < ymax]
            m_legacy, days, wc = _parse_month_quadrant(qitems, cols, y_start, y_end)
            if m_legacy in month_days:
                raise LowConfidenceError(
                    f"Duplicate month grid found: {m_legacy}.",
                    pdf_unreadable=True,
                )
            month_days[m_legacy] = days
            weekday_checks += wc

        legend_items = [it for it in items if it.x >= right_grid_edge and it.text in LEGEND_TOKENS]
        if legend_items:
            list_y_max = min(it.y for it in legend_items) - 2.0
        else:
            list_y_max = wd_header_y - 15.0
        all_events.extend(parse_right_column_events(items, right_grid_edge, list_y_max, y_min))

    assert samvat_seen is not None and year_span is not None
    if set(month_days.keys()) != set(NANAKSHAHI_MONTHS.keys()):
        missing = set(NANAKSHAHI_MONTHS.keys()) - set(month_days.keys())
        raise LowConfidenceError(
            f"Missing Nanakshahi month grids: {sorted(missing)}",
            pdf_unreadable=True,
        )

    ordered_months = sorted(NANAKSHAHI_MONTHS, key=lambda m: NANAKSHAHI_MONTHS[m][0])
    sangrands: List[Tuple[str, datetime.date]] = []
    masyas: List[datetime.date] = []
    puranmashis: List[datetime.date] = []
    prev_date: Optional[datetime.date] = None

    for m_legacy in ordered_months:
        days = month_days[m_legacy]
        sangrands.append((m_legacy, days[1].gregorian_date))
        for dn in sorted(days):
            cell = days[dn]
            if prev_date is not None and cell.gregorian_date != prev_date + datetime.timedelta(days=1):
                raise LowConfidenceError(
                    f"Date discontinuity at {m_legacy} {dn}: {prev_date} -> {cell.gregorian_date}.",
                    pdf_unreadable=True,
                )
            prev_date = cell.gregorian_date
            found_masya = False
            found_puranmashi = False
            for tithi in cell.tithis:
                for kind in TITHI_15_RE.findall(tithi):
                    if kind == "vdI":
                        found_masya = True
                    elif kind == "sudI":
                        found_puranmashi = True
            if found_masya:
                masyas.append(cell.gregorian_date)
            if found_puranmashi:
                puranmashis.append(cell.gregorian_date)

    first_date = month_days[ordered_months[0]][1].gregorian_date
    last_date = prev_date
    assert last_date is not None
    if first_date.year != year_span[0] or last_date.year != year_span[1]:
        raise LowConfidenceError(
            f"Grid dates ({first_date}..{last_date}) disagree with header years {year_span}.",
            pdf_unreadable=True,
        )

    if len(sangrands) != 12:
        raise LowConfidenceError(
            f"Expected 12 Sangrands, found {len(sangrands)}.",
            pdf_unreadable=True,
        )
    if not (12 <= len(masyas) <= 13):
        raise LowConfidenceError(
            f"Expected 12 or 13 Masya dates, found {len(masyas)}.",
            pdf_unreadable=True,
        )
    if not (12 <= len(puranmashis) <= 13):
        raise LowConfidenceError(
            f"Expected 12 or 13 Puranmashi dates, found {len(puranmashis)}.",
            pdf_unreadable=True,
        )
    if len(all_events) < 40:
        raise LowConfidenceError(
            f"Too few list events found: {len(all_events)}.",
            pdf_unreadable=True,
        )

    for ev in all_events:
        grid = month_days[ev.nanakshahi_month]
        if ev.day_start not in grid or ev.day_end not in grid:
            raise LowConfidenceError(
                f"Event date {ev.day_start}-{ev.day_end} {ev.nanakshahi_month} "
                f"is outside month grid ({len(grid)} days): {ev.unicode_title}",
                pdf_unreadable=True,
            )
        if ("ਵੈਸਾਖੀ" in ev.unicode_title or "ਮਾਘੀ" in ev.unicode_title) and ev.day_start != 1:
            raise LowConfidenceError(
                f"Grid disagrees with list: {ev.unicode_title} expected on day 1, found {ev.day_start}.",
                pdf_unreadable=True,
            )

    # validTo is the LAST day of the calendar, inclusive.
    return ParsedCalendar(
        samvat=samvat_seen,
        year_start=year_span[0],
        year_end=year_span[1],
        valid_to=last_date,
        month_days=month_days,
        sangrands=sangrands,
        masyas=masyas,
        puranmashis=puranmashis,
        events=all_events,
        weekday_checks=weekday_checks,
    )


def load_names(names_path: Path) -> NamesTable:
    """Load shared/calendar/names.json."""
    raw = json.loads(names_path.read_text(encoding="utf-8"))
    entries: Dict[str, NameEntry] = {}
    for item in raw.get("entries", []):
        key = normalize_key(item["key"])
        entry = NameEntry(
            key=key,
            id_base=item["id"],
            title_en=item["title"]["en"],
            title_pa=item["title"]["pa"],
            event_type=item["type"],
            notify=bool(item["notify"]),
        )
        if entry.event_type not in ALLOWED_EVENT_TYPES:
            raise ValueError(f"Invalid event type in names.json: {entry.event_type}")
        entries[key] = entry
    excluded = frozenset(normalize_key(item["key"]) for item in raw.get("excluded", []))
    return NamesTable(entries=entries, excluded=excluded)


def load_latest_calendar(calendar_dir: Path) -> Tuple[Path, dict]:
    """Load the highest-samvat sgpc-*.json file from calendar_dir."""
    candidates: List[Tuple[int, Path, dict]] = []
    for path in sorted(calendar_dir.glob("sgpc-*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        samvat = int(data["samvat"])
        candidates.append((samvat, path, data))
    if not candidates:
        raise FileNotFoundError(f"No sgpc-*.json found in {calendar_dir}")
    candidates.sort(key=lambda item: item[0], reverse=True)
    _, path, data = candidates[0]
    return path, data


def _assign_lunar_ids(
    samvat: int, kind: str, dates: Sequence[datetime.date], year_start: int
) -> List[Tuple[str, datetime.date]]:
    """Assign stable IDs like 558-masya-jan, avoiding duplicates across year wrap or blue moons."""
    by_month_abbr: Dict[str, List[datetime.date]] = {}
    for d in sorted(dates):
        by_month_abbr.setdefault(MONTH_ABBR[d.month], []).append(d)

    out: List[Tuple[str, datetime.date]] = []
    used = set()
    for d in sorted(dates):
        abbr = MONTH_ABBR[d.month]
        same_abbr = by_month_abbr[abbr]
        years_present = {x.year for x in same_abbr}
        if len(same_abbr) == 1:
            eid = f"{samvat}-{kind}-{abbr}"
        elif len(years_present) > 1 and d.year == year_start:
            eid = f"{samvat}-{kind}-{abbr}-{d.year}"
        else:
            eid = f"{samvat}-{kind}-{abbr}"
        if eid in used:
            n = 2
            while f"{eid}-{n}" in used:
                n += 1
            eid = f"{eid}-{n}"
        used.add(eid)
        out.append((eid, d))
    return out


def _apply_anniversary_count(title_en: str, title_pa: str, raw_unicode_title: str) -> Tuple[str, str]:
    """Append '(N years)' / '(N ਸਾਲਾ)' only when SGPC's own title includes an anniversary count."""
    count = extract_anniversary_count(raw_unicode_title)
    if not count:
        return title_en, title_pa
    en_out = title_en
    pa_out = title_pa
    if f"({count} years)" not in en_out:
        en_out = f"{en_out} ({count} years)"
    if "ਸਾਲਾ" not in pa_out:
        pa_out = f"{pa_out} ({count.translate(ASCII_TO_GURMUKHI)} ਸਾਲਾ)"
    return en_out, pa_out


def _guess_event_type(pa_title: str) -> str:
    if "ਸ਼ਹੀਦੀ" in pa_title:
        return "shaheedi"
    if "ਭਗਤ" in pa_title:
        return "bhagat"
    if any(tok in pa_title for tok in ("ਗੁਰਪੁਰਬ", "ਗੁਰਿਆਈ", "ਜੋਤੀ-ਜੋਤਿ", "ਵਿਆਹ ਪੁਰਬ")):
        return "gurpurab"
    return "historic"


def _unknown_id(samvat: int, key: str, date_str: str) -> str:
    digest = hashlib.sha1(f"{key}|{date_str}".encode("utf-8")).hexdigest()[:8]
    return f"{samvat}-unknown-{digest}"


def build_calendar_events(
    parsed: ParsedCalendar, names: NamesTable
) -> Tuple[dict, List[dict], List[dict]]:
    """Build a draft calendar dict plus unknown events and their source metadata."""
    samvat = parsed.samvat
    events: List[dict] = []
    unknown: List[dict] = []
    unknown_meta: List[dict] = []
    used_ids = set()

    for m_legacy, gdate in parsed.sangrands:
        _, _, pa_month = NANAKSHAHI_MONTHS[m_legacy]
        key = normalize_key(f"ਸੰਗਰਾਂਦ ({pa_month})")
        entry = names.entries.get(key)
        if entry is None:
            eid = _unknown_id(samvat, key, gdate.isoformat())
            ev = {
                "id": eid,
                "date": gdate.isoformat(),
                "title": {"en": "", "pa": key},
                "type": "sangrand",
                "notify": False,
            }
            unknown.append(ev)
            unknown_meta.append({"id": eid, "date": gdate.isoformat(), "pa": key, "legacy": f"01 {m_legacy}"})
        else:
            eid = f"{samvat}-{entry.id_base}"
            ev = {
                "id": eid,
                "date": gdate.isoformat(),
                "title": {"en": entry.title_en, "pa": entry.title_pa},
                "type": entry.event_type,
                "notify": entry.notify,
            }
        used_ids.add(eid)
        events.append(ev)

    for kind, key, dates in (
        ("masya", "ਮੱਸਿਆ", parsed.masyas),
        ("puranmashi", "ਪੂਰਨਮਾਸੀ", parsed.puranmashis),
    ):
        entry = names.entries.get(normalize_key(key))
        for eid, gdate in _assign_lunar_ids(samvat, kind, dates, parsed.year_start):
            if entry is None:
                ev = {
                    "id": eid,
                    "date": gdate.isoformat(),
                    "title": {"en": "", "pa": key},
                    "type": kind,
                    "notify": False,
                }
                unknown.append(ev)
                unknown_meta.append({"id": eid, "date": gdate.isoformat(), "pa": key, "legacy": f"{kind} grid"})
            else:
                ev = {
                    "id": eid,
                    "date": gdate.isoformat(),
                    "title": {"en": entry.title_en, "pa": entry.title_pa},
                    "type": entry.event_type,
                    "notify": entry.notify,
                }
            used_ids.add(eid)
            events.append(ev)

    for raw in parsed.events:
        key = normalize_key(raw.unicode_title)
        if key in names.excluded:
            continue
        gdate = parsed.month_days[raw.nanakshahi_month][raw.day_start].gregorian_date
        entry = names.entries.get(key)
        if entry is None:
            eid = _unknown_id(samvat, key, gdate.isoformat())
            ev = {
                "id": eid,
                "date": gdate.isoformat(),
                "title": {"en": "", "pa": raw.unicode_title},
                "type": _guess_event_type(raw.unicode_title),
                "notify": False,
            }
            unknown.append(ev)
            unknown_meta.append(
                {
                    "id": eid,
                    "date": gdate.isoformat(),
                    "pa": raw.unicode_title,
                    "legacy": raw.legacy_title,
                }
            )
        else:
            eid = f"{samvat}-{entry.id_base}"
            if eid in used_ids:
                suffix = 2
                while f"{eid}-{suffix}" in used_ids:
                    suffix += 1
                eid = f"{eid}-{suffix}"
            title_en, title_pa = _apply_anniversary_count(
                entry.title_en, entry.title_pa, raw.unicode_title
            )
            ev = {
                "id": eid,
                "date": gdate.isoformat(),
                "title": {"en": title_en, "pa": title_pa},
                "type": entry.event_type,
                "notify": entry.notify,
            }
        used_ids.add(eid)
        events.append(ev)

    events.sort(key=lambda e: (e["date"], e["id"]))
    unknown.sort(key=lambda e: (e["date"], e["id"]))
    unknown_meta.sort(key=lambda m: (m["date"], m["id"]))
    draft = {
        "schema": SCHEMA_VERSION,
        "samvat": samvat,
        "validTo": parsed.valid_to.isoformat(),
        "events": events,
    }
    return draft, unknown, unknown_meta


def compare_calendars(
    current: dict,
    candidate: dict,
    today: datetime.date,
    window_end: Optional[str] = None,
) -> Dict[str, List[dict]]:
    """Compare events in [today, window_end] by id, date, and metadata/text fields."""
    cur_valid_to = str(current.get("validTo", ""))
    can_valid_to = str(candidate.get("validTo", ""))
    valid_to_str = window_end if window_end is not None else cur_valid_to
    today_str = today.isoformat()

    current_all = {e["id"]: e for e in current.get("events", [])}
    candidate_all = {e["id"]: e for e in candidate.get("events", [])}

    current_win = {
        eid: e for eid, e in current_all.items() if today_str <= e["date"] <= valid_to_str
    }
    candidate_win = {
        eid: e for eid, e in candidate_all.items() if today_str <= e["date"] <= valid_to_str
    }

    changed: List[dict] = []
    missing: List[dict] = []
    extra: List[dict] = []
    meta_changed: List[dict] = []
    valid_to_changed: List[dict] = []

    if cur_valid_to and can_valid_to and cur_valid_to != can_valid_to:
        valid_to_changed.append(
            {
                "id": "validTo",
                "current_date": cur_valid_to,
                "sgpc_date": can_valid_to,
                "title": "Calendar end date (validTo)",
            }
        )

    for eid in sorted(set(current_win) | set(candidate_win)):
        in_cur = eid in current_win
        in_can = eid in candidate_win
        if in_cur and in_can:
            cur_ev = current_win[eid]
            can_ev = candidate_win[eid]
            if cur_ev["date"] != can_ev["date"]:
                changed.append(
                    {
                        "id": eid,
                        "current_date": cur_ev["date"],
                        "sgpc_date": can_ev["date"],
                        "title": cur_ev["title"]["en"] or can_ev["title"]["pa"],
                    }
                )
            else:
                cur_en = str(cur_ev.get("title", {}).get("en", "")).strip()
                can_en = str(can_ev.get("title", {}).get("en", "")).strip()
                cur_pa = str(cur_ev.get("title", {}).get("pa", "")).strip()
                can_pa = str(can_ev.get("title", {}).get("pa", "")).strip()
                cur_type = cur_ev.get("type")
                can_type = can_ev.get("type")
                cur_notify = bool(cur_ev.get("notify"))
                can_notify = bool(can_ev.get("notify"))
                field_diffs = []
                if cur_notify != can_notify:
                    field_diffs.append(("notify", str(cur_notify).lower(), str(can_notify).lower()))
                if cur_type != can_type:
                    field_diffs.append(("type", str(cur_type), str(can_type)))
                if cur_en != can_en:
                    field_diffs.append(("title.en", cur_en, can_en))
                if cur_pa != can_pa:
                    field_diffs.append(("title.pa", cur_pa, can_pa))
                for fname, cur_val, can_val in field_diffs:
                    meta_changed.append(
                        {
                            "id": eid,
                            "date": cur_ev["date"],
                            "field": fname,
                            "current": cur_val,
                            "sgpc": can_val,
                        }
                    )
        elif in_cur and not in_can:
            if eid in candidate_all:
                changed.append(
                    {
                        "id": eid,
                        "current_date": current_win[eid]["date"],
                        "sgpc_date": candidate_all[eid]["date"],
                        "title": current_win[eid]["title"]["en"] or current_win[eid]["title"]["pa"],
                    }
                )
            else:
                missing.append(
                    {
                        "id": eid,
                        "current_date": current_win[eid]["date"],
                        "sgpc_date": "",
                        "title": current_win[eid]["title"]["en"] or current_win[eid]["title"]["pa"],
                    }
                )
        elif in_can and not in_cur:
            if eid in current_all:
                changed.append(
                    {
                        "id": eid,
                        "current_date": current_all[eid]["date"],
                        "sgpc_date": candidate_win[eid]["date"],
                        "title": candidate_win[eid]["title"]["en"] or candidate_win[eid]["title"]["pa"],
                    }
                )
            else:
                extra.append(
                    {
                        "id": eid,
                        "current_date": "",
                        "sgpc_date": candidate_win[eid]["date"],
                        "title": candidate_win[eid]["title"]["en"] or candidate_win[eid]["title"]["pa"],
                    }
                )

    return {
        "changed": changed,
        "missing": missing,
        "extra": extra,
        "valid_to_changed": valid_to_changed,
        "meta_changed": meta_changed,
    }


def build_ai_message_unknown_events(unknown_meta: Sequence[dict]) -> str:
    """Build a self-contained prompt to paste into any AI to translate unknown events."""
    lines = [
        "Please provide clear English titles (title.en) for the following Sikh calendar events from SGPC's official Nanakshahi PDF.",
        "Return ONLY JSON matching this format: [{\"id\": \"...\", \"title\": {\"en\": \"...\", \"pa\": \"...\"}}].",
        "Rules:",
        "- Keep each id, date, and Punjabi title (title.pa) exact.",
        "- Do not guess. If any name or legacy text looks garbled or unclear, set title.en to \"UNCLEAR: <short note>\" and explain briefly after the JSON.",
        "",
        "Events needing title.en:",
    ]
    for item in unknown_meta:
        lines.append(
            f"- date: {item['date']} | id: {item['id']} | pa: {item['pa']} | SGPC legacy text: {item['legacy']}"
        )
    return "\n".join(lines)


def build_ai_message_unreadable_pdf(
    pdf_source: str,
    reason: str,
    extracted_text: str,
    max_text_chars: int = MAX_AI_TEXT_CHARS,
) -> str:
    """Build a self-contained prompt to paste into any AI when a PDF cannot be parsed."""
    text = (extracted_text or "").strip()
    if len(text) > max_text_chars:
        text = text[:max_text_chars].rstrip() + "\n\n[Truncated]"

    lines = [
        "An automated script could not reliably read SGPC's official Nanakshahi calendar PDF.",
        f"Source: {pdf_source}",
        f"Script error: {reason}",
        "",
        "Please extract all events with Gregorian dates into JSON matching this exact format:",
        '{ "schema": 1, "samvat": 559, "validTo": "YYYY-MM-DD", "events": [ ... ] }',
        "",
        "Rules:",
        "- validTo is the LAST day of the calendar year, inclusive (YYYY-MM-DD).",
        "- Allowed type values: gurpurab, shaheedi, sangrand, puranmashi, masya, bhagat, historic.",
        "- notify must be true ONLY for: Sangrand, Parkash/Gurgaddi/Joti-Jot/Shaheedi Gurpurabs of the Guru Sahibaan, first Parkash of Sri Guru Granth Sahib, Vaisakhi, Bandi Chhor Divas, Hola Mahalla, Maghi. Set notify false for everything else (including Viah Purab, Masya, Puranmashi, Bhagat days, historic days).",
        "- Exclude pure government holidays (e.g. India Independence Day).",
        "- Do not guess any date or name. Mark anything unclear explicitly instead of inventing values.",
        "- Example event:",
        '  {"id": "558-parkash-guru-gobind-singh", "date": "2027-01-15", "title": {"en": "Parkash Gurpurab Sri Guru Gobind Singh Ji", "pa": "ਪ੍ਰਕਾਸ਼ ਗੁਰਪੁਰਬ ਸ੍ਰੀ ਗੁਰੂ ਗੋਬਿੰਦ ਸਿੰਘ ਸਾਹਿਬ ਜੀ"}, "type": "gurpurab", "notify": true}',
        "",
    ]
    if text:
        lines.extend(
            [
                "Extracted PDF text (legacy Gurmukhi font layout, AnmolLipi/GurbaniAkhar):",
                text,
            ]
        )
    else:
        lines.append(
            "No text could be extracted from the PDF. Please attach the SGPC PDF file directly to your message."
        )
    return "\n".join(lines)


def build_report(
    status: str,
    today: datetime.date,
    current_samvat: Optional[int],
    valid_to: Optional[str],
    pdf_source: str,
    pdf_samvat: Optional[int] = None,
    sgpc_valid_to: Optional[str] = None,
    diffs: Optional[Dict[str, List[dict]]] = None,
    unknown_meta: Optional[Sequence[dict]] = None,
    reason: Optional[str] = None,
    draft_path: Optional[Path] = None,
    page_warnings: Optional[Sequence[str]] = None,
    other_newer_pdfs: Optional[Sequence[str]] = None,
    unchecked_candidates: int = 0,
    pdf_unreadable: bool = False,
    extracted_text: str = "",
) -> str:
    """Build a concise Markdown report for the check result."""
    effective_valid_to = sgpc_valid_to or valid_to
    days_left: Optional[int] = None
    if effective_valid_to:
        try:
            valid_to_date = datetime.date.fromisoformat(effective_valid_to)
            days_left = (valid_to_date - today).days
        except ValueError:
            days_left = None

    lines = [
        f"## SGPC calendar check: {status}",
        "",
        f"- **Checked:** {today.isoformat()}",
    ]
    sgpc_diff_note = (
        f", SGPC says `{sgpc_valid_to}`"
        if sgpc_valid_to and valid_to and sgpc_valid_to != valid_to
        else ""
    )
    if current_samvat is not None and valid_to and days_left is not None:
        days_label = format_days_left(days_left)
        lines.append(
            f"- **Current calendar:** Samvat {current_samvat} (validTo `{valid_to}`{sgpc_diff_note}, **{days_label}**)"
        )
    elif current_samvat is not None and valid_to:
        lines.append(f"- **Current calendar:** Samvat {current_samvat} (validTo `{valid_to}`{sgpc_diff_note})")
    elif current_samvat is not None:
        lines.append(f"- **Current calendar:** Samvat {current_samvat}")
    else:
        lines.append("- **Current calendar:** (unavailable)")

    if pdf_samvat is not None:
        lines.append(f"- **SGPC PDF samvat:** {pdf_samvat}")
    lines.append(f"- **SGPC link:** {pdf_source}")
    if draft_path is not None:
        lines.append(f"- **Draft file:** `{draft_path.name}`")
    if unchecked_candidates > 0:
        lines.append(
            f"- **Unchecked calendar links:** {unchecked_candidates} older recognised PDF(s) were not checked (limit: {MAX_CANDIDATE_PDFS})."
        )

    if page_warnings:
        lines.extend(["", "### Fetch warnings", ""])
        for warn in page_warnings:
            lines.append(f"- {warn}")

    if status != STATUS_NEW_CALENDAR and days_left is not None and effective_valid_to and days_left <= EXPIRY_WARNING_DAYS:
        if days_left > 0:
            detail = (
                f"Only **{days_left} day** remains"
                if days_left == 1
                else f"Only **{days_left} days** remain"
            )
            msg = f"{detail} until `validTo` (`{effective_valid_to}`, inclusive) and no newer SGPC calendar has been published yet."
        elif days_left == 0:
            msg = f"Today (`{effective_valid_to}`) is the **last day** of Samvat {current_samvat} and no newer SGPC calendar has been published yet."
        else:
            ago = abs(days_left)
            unit = "day" if ago == 1 else "days"
            msg = f"This calendar **ended {ago} {unit} ago** (`{effective_valid_to}`) and no newer SGPC calendar has been published yet."
        lines.extend(["", f"> **Warning:** {msg}"])

    if reason:
        lines.extend(["", f"**Reason:** {reason}"])

    if other_newer_pdfs:
        lines.extend(["", "### Other newer PDFs on SGPC's site", ""])
        for link in list(other_newer_pdfs)[:MAX_OTHER_NEWER_PDFS]:
            lines.append(f"- {link}")

    if diffs is not None:
        rows = []
        for item in diffs.get("valid_to_changed", []):
            rows.append(("Changed", item["id"], item["current_date"], item["sgpc_date"], item["title"]))
        for item in diffs.get("changed", []):
            rows.append(("Changed", item["id"], item["current_date"], item["sgpc_date"], item["title"]))
        for item in diffs.get("missing", []):
            rows.append(("Missing in SGPC", item["id"], item["current_date"], "-", item["title"]))
        for item in diffs.get("extra", []):
            rows.append(("Extra in SGPC", item["id"], "-", item["sgpc_date"], item["title"]))
        if rows:
            lines.extend(
                [
                    "",
                    "### Differences",
                    "",
                    "| Change | ID | Current | SGPC | Event |",
                    "| --- | --- | --- | --- | --- |",
                ]
            )
            for kind, eid, cur_d, sgpc_d, title in rows:
                safe_title = title.replace("|", "\\|")
                lines.append(f"| {kind} | `{eid}` | {cur_d} | {sgpc_d} | {safe_title} |")

        meta_rows = diffs.get("meta_changed", [])
        if meta_rows:
            lines.extend(
                [
                    "",
                    "### Text or setting differences",
                    "",
                    "| ID | Date | Field | Current | SGPC |",
                    "| --- | --- | --- | --- | --- |",
                ]
            )
            for item in meta_rows:
                cur_v = str(item["current"]).replace("|", "\\|")
                sgpc_v = str(item["sgpc"]).replace("|", "\\|")
                lines.append(f"| `{item['id']}` | {item['date']} | `{item['field']}` | {cur_v} | {sgpc_v} |")

    if unknown_meta:
        lines.extend(
            [
                "",
                f"### Unknown events ({len(unknown_meta)})",
                "",
                'Fill in `title.en` before publishing (these were saved with `title.en: ""` and `notify: false`):',
                "",
                "| Date | ID | Punjabi title |",
                "| --- | --- | --- |",
            ]
        )
        for item in unknown_meta:
            safe_pa = item["pa"].replace("|", "\\|")
            lines.append(f"| {item['date']} | `{item['id']}` | {safe_pa} |")

        ai_prompt = build_ai_message_unknown_events(unknown_meta)
        fence = make_code_fence(ai_prompt)
        lines.extend(
            [
                "",
                "### Message to paste into an AI (optional)",
                "",
                "Check every date and name against the SGPC PDF before importing.",
                "",
                fence,
                ai_prompt,
                fence,
            ]
        )
    elif pdf_unreadable:
        ai_prompt = build_ai_message_unreadable_pdf(
            pdf_source=pdf_source,
            reason=reason or "PDF could not be read",
            extracted_text=extracted_text,
        )
        fence = make_code_fence(ai_prompt)
        note = "Check every date and name against the SGPC PDF before importing."
        if not (extracted_text or "").strip():
            note = "No text could be extracted from the PDF — attach the PDF file if you paste this. " + note
        lines.extend(
            [
                "",
                "### Message to paste into an AI (optional)",
                "",
                note,
                "",
                fence,
                ai_prompt,
                fence,
            ]
        )

    lines.append("")
    return "\n".join(lines)


def _close_unclosed_fence(text: str) -> str:
    """If text ends inside an open backtick code fence, return the closing fence string."""
    open_fence: Optional[str] = None
    for line in text.splitlines():
        stripped = line.lstrip()
        m = re.match(r"^(`{3,})", stripped)
        if not m:
            continue
        ticks = m.group(1)
        if open_fence is None:
            open_fence = ticks
        elif len(ticks) >= len(open_fence) and stripped[len(ticks) :].strip() == "":
            open_fence = None
    return f"\n{open_fence}" if open_fence is not None else ""


def build_issue_body(
    report_md: str,
    draft_path: Optional[Path] = None,
    max_chars: int = MAX_ISSUE_BODY_CHARS,
) -> str:
    """Assemble a GitHub issue body safely within max_chars using safe code fences."""
    report = report_md.rstrip()
    draft_block = ""
    draft_name = ""
    if draft_path is not None and draft_path.is_file():
        draft_name = draft_path.name
        draft_json = draft_path.read_text(encoding="utf-8").rstrip()
        fence = make_code_fence(draft_json)
        draft_block = "\n".join(
            [
                "",
                "",
                "<details>",
                f"<summary>Draft JSON ({draft_name})</summary>",
                "",
                f"{fence}json",
                draft_json,
                fence,
                "",
                "</details>",
                "",
            ]
        )
        combined = report + draft_block
        if len(combined) <= max_chars:
            return combined
        omitted_note = (
            f"\n\n> **Note:** Draft JSON (`{draft_name}`) was omitted from this issue body "
            "because the combined text exceeds GitHub's size limit. Download it from this run's artifact.\n"
        )
    else:
        omitted_note = "\n"

    if len(report) + len(omitted_note) <= max_chars:
        return report + omitted_note

    cut_note = "\n\n[Report truncated to fit GitHub's issue size limit. See the full report.md in this run's artifact.]\n"
    tail = cut_note + (omitted_note.strip() + "\n" if draft_name else "")
    keep = max(0, max_chars - len(tail))
    truncated = report[:keep].rstrip()
    closing = _close_unclosed_fence(truncated)
    while closing and len(truncated) + len(closing) + len(tail) > max_chars and keep > 0:
        keep = max(0, keep - len(closing) - 4)
        truncated = report[:keep].rstrip()
        closing = _close_unclosed_fence(truncated)
    return truncated + closing + tail


def find_newest_sgpc_pdf(
    work_dir: Path,
) -> Tuple[str, Path, ParsedCalendar, List[str], List[str], int]:
    """Fetch SGPC pages, inspect top candidate PDFs, and return the highest internal samvat.

    Weak candidates (recognised only by a 5xx/6xx number in the file name) do not
    consume the strong candidate limit and do not cause 'Could not check' if they fail
    when a valid calendar was parsed; instead, newer failed weak links are listed under
    'Other newer PDFs on SGPC's site'.
    """
    strong_candidates: List[str] = []
    weak_candidates: List[str] = []
    all_other: List[str] = []
    seen_strong = set()
    seen_weak = set()
    seen_other = set()
    page_warnings: List[str] = []
    for page_url in SGPC_PAGES:
        try:
            html = fetch_url(page_url).decode("utf-8", errors="replace")
            strong, weak, others = classify_sgpc_pdf_links_detailed(html, page_url)
            for link in strong:
                if link not in seen_strong:
                    seen_strong.add(link)
                    strong_candidates.append(link)
            for link in weak:
                if link not in seen_strong and link not in seen_weak:
                    seen_weak.add(link)
                    weak_candidates.append(link)
            for link in others:
                if link not in seen_strong and link not in seen_weak and link not in seen_other:
                    seen_other.add(link)
                    all_other.append(link)
        except Exception as exc:
            page_warnings.append(f"Could not fetch `{page_url}`: {exc}")

    if not strong_candidates and not weak_candidates:
        detail = "; ".join(page_warnings) if page_warnings else "no matching calendar PDF links found"
        raise LowConfidenceError(
            f"Could not find SGPC calendar PDF link ({detail}).",
            pdf_unreadable=False,
        )

    strong_candidates.sort(key=_link_sort_key, reverse=True)
    weak_candidates.sort(key=_link_sort_key, reverse=True)
    unchecked_count = max(0, len(strong_candidates) - MAX_CANDIDATE_PDFS)

    best: Optional[Tuple[int, bool, int, str, Path, ParsedCalendar]] = None
    strong_failures: List[Tuple[int, str, str, str]] = []
    weak_failures: List[Tuple[str, str, str]] = []

    for rank_idx, pdf_url in enumerate(strong_candidates[:MAX_CANDIDATE_PDFS]):
        pdf_path = work_dir / f"candidate-{rank_idx + 1}.pdf"
        try:
            data = fetch_url(pdf_url)
            if not data.startswith(b"%PDF"):
                strong_failures.append((rank_idx, pdf_url, "not a PDF file", ""))
                continue
            pdf_path.write_bytes(data)
            parsed = parse_sgpc_pdf(pdf_path)
            if best is None or parsed.samvat > best[0]:
                best = (parsed.samvat, True, rank_idx, pdf_url, pdf_path, parsed)
        except LowConfidenceError as exc:
            partial = exc.extracted_text or extract_best_effort_text(pdf_path)
            strong_failures.append((rank_idx, pdf_url, str(exc), partial))
        except Exception as exc:
            strong_failures.append((rank_idx, pdf_url, str(exc), ""))

    for w_idx, pdf_url in enumerate(weak_candidates[:MAX_CANDIDATE_PDFS]):
        pdf_path = work_dir / f"weak-{w_idx + 1}.pdf"
        try:
            data = fetch_url(pdf_url)
            if not data.startswith(b"%PDF"):
                weak_failures.append((pdf_url, "not a PDF file", ""))
                all_other.append(pdf_url)
                continue
            pdf_path.write_bytes(data)
            parsed = parse_sgpc_pdf(pdf_path)
            if best is None or parsed.samvat > best[0]:
                best = (parsed.samvat, False, w_idx, pdf_url, pdf_path, parsed)
        except LowConfidenceError as exc:
            partial = exc.extracted_text or extract_best_effort_text(pdf_path)
            weak_failures.append((pdf_url, str(exc), partial))
            all_other.append(pdf_url)
        except Exception as exc:
            weak_failures.append((pdf_url, str(exc), ""))
            all_other.append(pdf_url)

    if best is None:
        combined_reasons = [f"{url}: {err}" for _, url, err, _ in strong_failures] + [
            f"{url}: {err}" for url, err, _ in weak_failures
        ]
        top_text = next(
            (txt for _, _, _, txt in strong_failures if txt),
            next((txt for _, _, txt in weak_failures if txt), ""),
        )
        raise LowConfidenceError(
            "Failed to parse any candidate SGPC calendar PDF: " + "; ".join(combined_reasons),
            extracted_text=top_text,
            pdf_unreadable=True,
        )

    _, best_is_strong, best_rank, pdf_url, pdf_path, parsed = best
    higher_failures = (
        [item for item in strong_failures if item[0] < best_rank]
        if best_is_strong
        else strong_failures
    )
    if higher_failures:
        detail = "; ".join(f"{url}: {err}" for _, url, err, _ in higher_failures)
        top_text = next((txt for _, _, _, txt in higher_failures if txt), "")
        raise LowConfidenceError(
            f"A newer-ranked SGPC PDF could not be checked ({detail}).",
            extracted_text=top_text,
            pdf_unreadable=True,
        )

    used_ym = _upload_year_month(pdf_url)
    other_newer: List[str] = []
    seen_newer = set()
    for link in all_other:
        if link == pdf_url or link in seen_strong or link in seen_newer:
            continue
        if _upload_year_month(link) > used_ym:
            seen_newer.add(link)
            other_newer.append(link)
    other_newer.sort(key=_link_sort_key, reverse=True)
    other_newer = other_newer[:MAX_OTHER_NEWER_PDFS]

    return pdf_url, pdf_path, parsed, page_warnings, other_newer, unchecked_count


def _write_outputs(
    out_dir: Path,
    status: str,
    report_md: str,
    current_samvat: Optional[int],
    valid_to: Optional[str],
    today: datetime.date,
    pdf_source: str,
    pdf_samvat: Optional[int],
    draft_path: Optional[Path],
    unknown_count: int,
    reason: Optional[str],
) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "report.md").write_text(report_md, encoding="utf-8")
    days_left: Optional[int] = None
    if valid_to:
        try:
            days_left = (datetime.date.fromisoformat(valid_to) - today).days
        except ValueError:
            days_left = None
    summary = {
        "status": status,
        "today": today.isoformat(),
        "current_samvat": current_samvat,
        "pdf_samvat": pdf_samvat,
        "valid_to": valid_to or "",
        "days_left": days_left,
        "pdf_source": pdf_source,
        "draft_path": str(draft_path) if draft_path else "",
        "unknown_count": unknown_count,
        "reason": reason or "",
    }
    (out_dir / "result.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def _write_github_output(github_output: Optional[Path], status: str, draft_path: Optional[Path]) -> None:
    if github_output is None:
        return
    clean_status = status.replace("\r", " ").replace("\n", " ")
    clean_draft = str(draft_path).replace("\r", " ").replace("\n", " ") if draft_path else ""
    with github_output.open("a", encoding="utf-8") as fh:
        fh.write(f"status={clean_status}\n")
        fh.write(f"draft_path={clean_draft}\n")


def _fail_could_not_check(
    out_dir: Path,
    github_output: Optional[Path],
    today: datetime.date,
    current_samvat: Optional[int],
    valid_to: Optional[str],
    pdf_source: str,
    reason: str,
    pdf_samvat: Optional[int] = None,
    page_warnings: Optional[Sequence[str]] = None,
    other_newer_pdfs: Optional[Sequence[str]] = None,
    unchecked_candidates: int = 0,
    pdf_unreadable: bool = False,
    extracted_text: str = "",
) -> int:
    report = build_report(
        status=STATUS_COULD_NOT_CHECK,
        today=today,
        current_samvat=current_samvat,
        valid_to=valid_to,
        pdf_source=pdf_source,
        pdf_samvat=pdf_samvat,
        reason=reason,
        page_warnings=page_warnings,
        other_newer_pdfs=other_newer_pdfs,
        unchecked_candidates=unchecked_candidates,
        pdf_unreadable=pdf_unreadable,
        extracted_text=extracted_text,
    )
    _write_outputs(
        out_dir,
        STATUS_COULD_NOT_CHECK,
        report,
        current_samvat,
        valid_to,
        today,
        pdf_source,
        pdf_samvat,
        None,
        0,
        reason,
    )
    _write_github_output(github_output, STATUS_COULD_NOT_CHECK, None)
    print(report)
    return 2


def main(argv: Optional[Sequence[str]] = None) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    default_calendar_dir = repo_root / "shared" / "calendar"

    ap = argparse.ArgumentParser(description="Check Sikh calendar against SGPC official PDF.")
    ap.add_argument("--pdf", type=Path, default=None, help="Local SGPC PDF path (offline mode).")
    ap.add_argument("--today", type=str, default=None, help="Override today date (YYYY-MM-DD).")
    ap.add_argument("--out", type=Path, default=Path("out"), help="Output directory for report/draft.")
    ap.add_argument(
        "--calendar-dir",
        type=Path,
        default=default_calendar_dir,
        help="Directory with sgpc-*.json.",
    )
    ap.add_argument("--names", type=Path, default=None, help="Path to names.json.")
    ap.add_argument("--write-draft", action="store_true", help="Write draft JSON even when No changes.")
    ap.add_argument(
        "--github-output",
        type=Path,
        default=None,
        help="Optional GITHUB_OUTPUT file to append status and draft_path.",
    )
    ap.add_argument(
        "--build-issue-body",
        type=Path,
        default=None,
        help="Build a GitHub issue body markdown file from --out and exit.",
    )
    args = ap.parse_args(argv)

    if args.build_issue_body is not None:
        report_md = (args.out / "report.md").read_text(encoding="utf-8")
        result = json.loads((args.out / "result.json").read_text(encoding="utf-8"))
        draft_raw = str(result.get("draft_path", "")).strip()
        draft_p = Path(draft_raw) if draft_raw else None
        body = build_issue_body(report_md, draft_p)
        args.build_issue_body.write_text(body, encoding="utf-8")
        return 0

    today = datetime.date.fromisoformat(args.today) if args.today else datetime.date.today()
    names_path = args.names if args.names else (args.calendar_dir / "names.json")
    pdf_source = f"local file `{args.pdf}`" if args.pdf else ", ".join(SGPC_PAGES)
    current_samvat: Optional[int] = None
    valid_to: Optional[str] = None
    page_warnings: List[str] = []
    other_newer_pdfs: List[str] = []
    unchecked_candidates = 0

    try:
        try:
            _, current = load_latest_calendar(args.calendar_dir)
            current_samvat = int(current["samvat"])
            valid_to = str(current["validTo"])
        except Exception as exc:
            return _fail_could_not_check(
                args.out,
                args.github_output,
                today,
                None,
                None,
                pdf_source,
                f"Could not load local calendar JSON: {exc}",
            )

        try:
            names = load_names(names_path)
        except Exception as exc:
            return _fail_could_not_check(
                args.out,
                args.github_output,
                today,
                current_samvat,
                valid_to,
                pdf_source,
                f"Could not load names.json ({names_path}): {exc}",
            )

        if args.pdf is not None:
            parsed = parse_sgpc_pdf(args.pdf)
        else:
            with tempfile.TemporaryDirectory() as tmp:
                (
                    pdf_url,
                    _,
                    parsed,
                    page_warnings,
                    other_newer_pdfs,
                    unchecked_candidates,
                ) = find_newest_sgpc_pdf(Path(tmp))
                pdf_source = pdf_url

        if parsed.samvat < current_samvat:
            reason = (
                f"Newest SGPC PDF is Samvat {parsed.samvat}, "
                f"older than current Samvat {current_samvat}."
            )
            return _fail_could_not_check(
                args.out,
                args.github_output,
                today,
                current_samvat,
                valid_to,
                pdf_source,
                reason,
                pdf_samvat=parsed.samvat,
                page_warnings=page_warnings,
                other_newer_pdfs=other_newer_pdfs,
                unchecked_candidates=unchecked_candidates,
            )

        draft, _unknown_events, unknown_meta = build_calendar_events(parsed, names)
        draft_path: Optional[Path] = None
        diffs: Optional[Dict[str, List[dict]]] = None
        report_valid_to = valid_to
        sgpc_valid_to_arg: Optional[str] = None

        if parsed.samvat > current_samvat:
            status = STATUS_NEW_CALENDAR
            args.out.mkdir(parents=True, exist_ok=True)
            draft_path = args.out / f"sgpc-{parsed.samvat}.json"
            draft_path.write_text(
                json.dumps(draft, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
            )
        else:
            sgpc_valid_to = parsed.valid_to.isoformat()
            sgpc_valid_to_arg = sgpc_valid_to
            if valid_to != sgpc_valid_to:
                report_valid_to = sgpc_valid_to
            diffs = compare_calendars(current, draft, today, window_end=sgpc_valid_to)
            has_diff = any(
                diffs[k] for k in ("changed", "missing", "extra", "valid_to_changed", "meta_changed")
            )
            days_left = (parsed.valid_to - today).days
            if has_diff:
                status = STATUS_DATES_CHANGED
            elif days_left <= EXPIRY_WARNING_DAYS:
                status = STATUS_CALENDAR_ENDS_SOON
            else:
                status = STATUS_NO_CHANGES
            if has_diff or args.write_draft:
                args.out.mkdir(parents=True, exist_ok=True)
                draft_path = args.out / f"sgpc-{parsed.samvat}.json"
                draft_path.write_text(
                    json.dumps(draft, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
                )

        if parsed.samvat > current_samvat or args.write_draft:
            reported_unknown_meta = unknown_meta
        else:
            today_s = today.isoformat()
            reported_unknown_meta = [m for m in unknown_meta if today_s <= m["date"] <= report_valid_to]

        report = build_report(
            status=status,
            today=today,
            current_samvat=current_samvat,
            valid_to=valid_to,
            pdf_source=pdf_source,
            pdf_samvat=parsed.samvat,
            sgpc_valid_to=sgpc_valid_to_arg,
            diffs=diffs,
            unknown_meta=reported_unknown_meta,
            draft_path=draft_path,
            page_warnings=page_warnings,
            other_newer_pdfs=other_newer_pdfs,
            unchecked_candidates=unchecked_candidates,
        )
        _write_outputs(
            args.out,
            status,
            report,
            current_samvat,
            report_valid_to,
            today,
            pdf_source,
            parsed.samvat,
            draft_path,
            len(reported_unknown_meta),
            None,
        )
        _write_github_output(args.github_output, status, draft_path)
        print(report)
        return 0
    except LowConfidenceError as exc:
        return _fail_could_not_check(
            args.out,
            args.github_output,
            today,
            current_samvat,
            valid_to,
            pdf_source,
            str(exc),
            page_warnings=page_warnings,
            other_newer_pdfs=other_newer_pdfs,
            unchecked_candidates=unchecked_candidates,
            pdf_unreadable=exc.pdf_unreadable,
            extracted_text=exc.extracted_text,
        )
    except Exception as exc:
        reason = f"Unexpected error ({type(exc).__name__}): {exc}"
        return _fail_could_not_check(
            args.out,
            args.github_output,
            today,
            current_samvat,
            valid_to,
            pdf_source,
            reason,
            page_warnings=page_warnings,
            other_newer_pdfs=other_newer_pdfs,
            unchecked_candidates=unchecked_candidates,
        )


if __name__ == "__main__":
    raise SystemExit(main())
