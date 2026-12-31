"""Offline unit tests for scripts/calendar/check_sgpc.py."""

from __future__ import annotations

import datetime
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import check_sgpc  # noqa: E402


def _make_parsed(
    samvat: int = 558,
    extra_events: list[check_sgpc.RawListEvent] | None = None,
    valid_to: datetime.date = datetime.date(2027, 3, 14),
) -> check_sgpc.ParsedCalendar:
    month_days: dict[str, dict[int, check_sgpc.GridDay]] = {}
    day = datetime.date(2026, 3, 14)
    sangrands = []
    for m in check_sgpc.NANAKSHAHI_MONTHS:
        sangrands.append((m, day))
        month_days[m] = {
            1: check_sgpc.GridDay(m, 1, day, ()),
            2: check_sgpc.GridDay(m, 2, day + datetime.timedelta(days=1), ()),
            7: check_sgpc.GridDay(m, 7, day + datetime.timedelta(days=6), ()),
        }
        day += datetime.timedelta(days=30)
    events = [
        check_sgpc.RawListEvent(
            nanakshahi_month="mwG",
            day_start=1,
            day_end=1,
            legacy_title="joV-mylw sRI mukqsr swihb (mwGI)",
            unicode_title=check_sgpc.legacy_to_unicode("joV-mylw sRI mukqsr swihb (mwGI)"),
        ),
    ]
    if extra_events:
        events.extend(extra_events)
    return check_sgpc.ParsedCalendar(
        samvat=samvat,
        year_start=2026,
        year_end=2027,
        valid_to=valid_to,
        month_days=month_days,
        sangrands=sangrands,
        masyas=[datetime.date(2027, 1, 7), datetime.date(2027, 3, 8)],
        puranmashis=[datetime.date(2027, 1, 22)],
        events=events,
        weekday_checks=366,
    )


def _sample_names() -> check_sgpc.NamesTable:
    return check_sgpc.NamesTable(
        entries={
            check_sgpc.normalize_key("ਸੰਗਰਾਂਦ (ਮਾਘ)"): check_sgpc.NameEntry(
                key=check_sgpc.normalize_key("ਸੰਗਰਾਂਦ (ਮਾਘ)"),
                id_base="sangrand-magh",
                title_en="Sangrand (Magh)",
                title_pa="ਸੰਗਰਾਂਦ (ਮਾਘ)",
                event_type="sangrand",
                notify=True,
            ),
            check_sgpc.normalize_key("ਮੱਸਿਆ"): check_sgpc.NameEntry(
                key="ਮੱਸਿਆ",
                id_base="masya",
                title_en="Masya (New Moon)",
                title_pa="ਮੱਸਿਆ",
                event_type="masya",
                notify=False,
            ),
            check_sgpc.normalize_key("ਪੂਰਨਮਾਸੀ"): check_sgpc.NameEntry(
                key="ਪੂਰਨਮਾਸੀ",
                id_base="puranmashi",
                title_en="Puranmashi (Full Moon)",
                title_pa="ਪੂਰਨਮਾਸੀ",
                event_type="puranmashi",
                notify=False,
            ),
            check_sgpc.normalize_key("ਜੋੜ-ਮੇਲਾ ਸ੍ਰੀ ਮੁਕਤਸਰ ਸਾਹਿਬ (ਮਾਘੀ)"): check_sgpc.NameEntry(
                key=check_sgpc.normalize_key("ਜੋੜ-ਮੇਲਾ ਸ੍ਰੀ ਮੁਕਤਸਰ ਸਾਹਿਬ (ਮਾਘੀ)"),
                id_base="maghi-muktsar",
                title_en="Maghi Jor Mela Sri Muktsar Sahib",
                title_pa="ਜੋੜ-ਮੇਲਾ ਸ੍ਰੀ ਮੁਕਤਸਰ ਸਾਹਿਬ (ਮਾਘੀ)",
                event_type="historic",
                notify=True,
            ),
            check_sgpc.normalize_key("ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ"): check_sgpc.NameEntry(
                key=check_sgpc.normalize_key("ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ"),
                id_base="janam-bhagat-ravidas",
                title_en="Birth Anniversary of Bhagat Ravidas Ji",
                title_pa="ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ",
                event_type="bhagat",
                notify=False,
            ),
        },
        excluded=frozenset({check_sgpc.normalize_key("ਭਾਰਤ ਦਾ ਅਜ਼ਾਦੀ ਦਿਵਸ")}),
    )


def _write_temp_cal_and_names(tmp_path: Path, valid_to: str = "2027-03-14", events: list | None = None):
    cal_dir = tmp_path / "cal"
    out_dir = tmp_path / "out"
    cal_dir.mkdir(exist_ok=True)
    (cal_dir / "sgpc-558.json").write_text(
        json.dumps(
            {
                "schema": 1,
                "samvat": 558,
                "validTo": valid_to,
                "events": events or [],
            }
        ),
        encoding="utf-8",
    )
    names = _sample_names()
    (cal_dir / "names.json").write_text(
        json.dumps(
            {
                "schema": 1,
                "excluded": [],
                "entries": [
                    {
                        "key": e.key,
                        "id": e.id_base,
                        "title": {"en": e.title_en, "pa": e.title_pa},
                        "type": e.event_type,
                        "notify": e.notify,
                    }
                    for e in names.entries.values()
                ],
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    return cal_dir, out_dir


class LinkFindingTests(unittest.TestCase):
    def test_orders_by_upload_path_first_and_allows_www(self) -> None:
        html = """
        <a href="https://sgpc.net/storage/2025/03/Calender-Nanakshahi-557.pdf">Calendar 557</a>
        <a href="/storage/2026/03/Calender_2026-1.pdf">Nanakshahi Calendar 558</a>
        <a href="https://www.sgpc.net/storage/2027/03/Calender_2027.pdf">Calendar 2027</a>
        <a href="/storage/2026/03/Jantri_558.pdf">Nanakshahi Jantri 558</a>
        <a href="https://evil.example/storage/2028/03/Calender_2028.pdf">Fake Calendar</a>
        <a href="https://sgpc.net/storage/2026/03/unrelated.pdf">Other doc</a>
        """
        links = check_sgpc.extract_calendar_pdf_links(html, "https://sgpc.net/nanakshahi-calendar-3/")
        self.assertEqual(
            links,
            [
                "https://www.sgpc.net/storage/2027/03/Calender_2027.pdf",
                "https://sgpc.net/storage/2026/03/Calender_2026-1.pdf",
                "https://sgpc.net/storage/2025/03/Calender-Nanakshahi-557.pdf",
            ],
        )

    def test_host_validation_and_user_agent(self) -> None:
        self.assertTrue(check_sgpc.is_allowed_sgpc_url("https://sgpc.net/a.pdf"))
        self.assertTrue(check_sgpc.is_allowed_sgpc_url("https://www.sgpc.net/a.pdf"))
        self.assertFalse(check_sgpc.is_allowed_sgpc_url("https://sub.sgpc.net/a.pdf"))
        self.assertFalse(check_sgpc.is_allowed_sgpc_url("https://sgpc.net.evil.com/a.pdf"))
        self.assertNotIn("nitnem", check_sgpc.USER_AGENT.lower())

    def test_higher_ranked_failure_fails_check(self) -> None:
        newer = "https://sgpc.net/storage/2027/03/Calender_2027.pdf"
        older = "https://sgpc.net/storage/2026/03/Calender_2026-1.pdf"
        html = f'<a href="{newer}">Cal 559</a><a href="{older}">Cal 558</a>'

        def fake_fetch(url: str):
            if url in check_sgpc.SGPC_PAGES:
                return html.encode("utf-8")
            if url == newer:
                raise RuntimeError("timeout")
            return b"%PDF-1.4 valid"

        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(check_sgpc, "fetch_url", side_effect=fake_fetch),
                mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=_make_parsed(558)),
            ):
                with self.assertRaises(check_sgpc.LowConfidenceError) as ctx:
                    check_sgpc.find_newest_sgpc_pdf(Path(tmp))
                self.assertIn(newer, str(ctx.exception))

    def test_older_candidate_failure_and_single_page_warning_still_succeed(self) -> None:
        newer = "https://sgpc.net/storage/2026/03/Calender_2026-1.pdf"
        older = "https://sgpc.net/storage/2025/03/Calender-Nanakshahi-557.pdf"
        html = f'<a href="{newer}">Cal 558</a><a href="{older}">Cal 557</a>'

        def fake_fetch(url: str):
            if url == check_sgpc.SGPC_PAGES[0]:
                raise RuntimeError("503")
            if url == check_sgpc.SGPC_PAGES[1]:
                return html.encode("utf-8")
            if url == older:
                raise RuntimeError("404")
            return b"%PDF-1.4 valid"

        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(check_sgpc, "fetch_url", side_effect=fake_fetch),
                mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=_make_parsed(558)),
            ):
                url, _, parsed, warnings, other_newer, unchecked = check_sgpc.find_newest_sgpc_pdf(Path(tmp))
                self.assertEqual(url, newer)
                self.assertEqual(parsed.samvat, 558)
                self.assertEqual(len(warnings), 1)
                self.assertIn(check_sgpc.SGPC_PAGES[0], warnings[0])
                self.assertEqual(other_newer, [])
                self.assertEqual(unchecked, 0)

    def test_recognises_spellings_gurmukhi_percent_encoded_and_other_newer_pdfs(self) -> None:
        encoded_pa = "%E0%A8%95%E0%A9%88%E0%A8%B2%E0%A9%B0%E0%A8%A1%E0%A8%B0.pdf"  # ਕੈਲੰਡਰ.pdf
        other_links = "\n".join(
            f'<a href="https://sgpc.net/storage/2027/04/notice-{i}.pdf">Notice {i}</a>'
            for i in range(12)
        )
        html = f"""
        <a href="https://sgpc.net/storage/2027/03/Calander-559.pdf">Download</a>
        <a href="https://sgpc.net/storage/2027/02/559.pdf">ਨਵਾਂ ਨਾਨਕਸ਼ਾਹੀ</a>
        <a href="https://sgpc.net/storage/2027/01/{encoded_pa}">PDF</a>
        <a href="https://sgpc.net/storage/2027/03/Jantri_559.pdf">Jantri</a>
        <a href="https://sgpc.net/storage/2025/01/old-notice.pdf">Old</a>
        {other_links}
        """
        cals, others = check_sgpc.classify_sgpc_pdf_links(html, "https://sgpc.net/")
        self.assertEqual(
            cals,
            [
                "https://sgpc.net/storage/2027/03/Calander-559.pdf",
                "https://sgpc.net/storage/2027/02/559.pdf",
                f"https://sgpc.net/storage/2027/01/{encoded_pa}",
            ],
        )
        self.assertEqual(len(others), 13)

        # Verify find_newest_sgpc_pdf caps other_newer_pdfs at 10 and reports unchecked > 12
        many_cals = "\n".join(
            f'<a href="https://sgpc.net/storage/2026/{(i % 12) + 1:02d}/cal-{550 + i}.pdf">Calendar</a>'
            for i in range(14)
        )
        page_html = many_cals + "\n" + other_links
        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(check_sgpc, "fetch_url", side_effect=lambda u: page_html.encode("utf-8") if u in check_sgpc.SGPC_PAGES else b"%PDF-1.4"),
                mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=_make_parsed(558)),
            ):
                _, _, _, _, other_newer, unchecked = check_sgpc.find_newest_sgpc_pdf(Path(tmp))
                self.assertEqual(len(other_newer), 10)
                self.assertEqual(unchecked, 2)
        report = check_sgpc.build_report(
            status=check_sgpc.STATUS_CALENDAR_ENDS_SOON,
            today=datetime.date(2027, 2, 12),
            current_samvat=558,
            valid_to="2027-03-14",
            pdf_source="https://sgpc.net/storage/2026/03/Calender_2026-1.pdf",
            pdf_samvat=558,
            other_newer_pdfs=other_newer,
            unchecked_candidates=2,
        )
        self.assertIn("Other newer PDFs on SGPC's site", report)
        self.assertIn("2 older recognised PDF(s) were not checked", report)

    def test_weak_candidates_do_not_break_status_or_crowd_out_strong(self) -> None:
        strong_558 = "https://sgpc.net/storage/2026/03/Calender_2026-1.pdf"
        weak_prog = "https://sgpc.net/storage/2026/11/650-saala-programme.pdf"
        weak_559 = "https://sgpc.net/storage/2027/03/559.pdf"

        # 1. Weak unparseable newer PDF -> succeeds with 558, lists weak link under Other newer PDFs
        html_weak_fail = f'<a href="{strong_558}">Calendar</a><a href="{weak_prog}">Programme</a>'

        def fake_fetch_1(url: str):
            if url in check_sgpc.SGPC_PAGES:
                return html_weak_fail.encode("utf-8")
            return b"%PDF-1.4"

        def fake_parse_1(path: Path):
            if path.name.startswith("weak-"):
                raise check_sgpc.LowConfidenceError("not a calendar", pdf_unreadable=True)
            return _make_parsed(558)

        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(check_sgpc, "fetch_url", side_effect=fake_fetch_1),
                mock.patch.object(check_sgpc, "parse_sgpc_pdf", side_effect=fake_parse_1),
            ):
                url, _, parsed, _, other_newer, unchecked = check_sgpc.find_newest_sgpc_pdf(Path(tmp))
                self.assertEqual(url, strong_558)
                self.assertEqual(parsed.samvat, 558)
                self.assertEqual(other_newer, [weak_prog])
                self.assertEqual(unchecked, 0)

        # 2. Weak parseable 559 PDF -> picked as New calendar ready (samvat 559)
        html_weak_559 = f'<a href="{strong_558}">Calendar</a><a href="{weak_559}">Download</a>'

        def fake_fetch_2(url: str):
            if url in check_sgpc.SGPC_PAGES:
                return html_weak_559.encode("utf-8")
            return b"%PDF-1.4"

        def fake_parse_2(path: Path):
            return _make_parsed(559) if path.name.startswith("weak-") else _make_parsed(558)

        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(check_sgpc, "fetch_url", side_effect=fake_fetch_2),
                mock.patch.object(check_sgpc, "parse_sgpc_pdf", side_effect=fake_parse_2),
            ):
                url, _, parsed, _, _, _ = check_sgpc.find_newest_sgpc_pdf(Path(tmp))
                self.assertEqual(url, weak_559)
                self.assertEqual(parsed.samvat, 559)

        # 3. Only weak candidates and none parses -> Could not check
        html_only_weak = f'<a href="{weak_prog}">Programme</a>'
        with tempfile.TemporaryDirectory() as tmp:
            with (
                mock.patch.object(
                    check_sgpc,
                    "fetch_url",
                    side_effect=lambda u: html_only_weak.encode("utf-8") if u in check_sgpc.SGPC_PAGES else b"%PDF-1.4",
                ),
                mock.patch.object(
                    check_sgpc,
                    "parse_sgpc_pdf",
                    side_effect=check_sgpc.LowConfidenceError("not a calendar", pdf_unreadable=True),
                ),
            ):
                with self.assertRaises(check_sgpc.LowConfidenceError):
                    check_sgpc.find_newest_sgpc_pdf(Path(tmp))

        # 4. Weak candidates do not consume the 12 strong slots
        strongs = "\n".join(
            f'<a href="https://sgpc.net/storage/2026/03/calendar-{i}.pdf">Cal</a>' for i in range(12)
        )
        weaks = "\n".join(
            f'<a href="https://sgpc.net/storage/2027/01/order-{510 + i}.pdf">Doc</a>' for i in range(5)
        )
        s_list, w_list, _ = check_sgpc.classify_sgpc_pdf_links_detailed(strongs + weaks, "https://sgpc.net/")
        self.assertEqual(len(s_list), 12)
        self.assertEqual(len(w_list), 5)


class LegacyAndAnniversaryTests(unittest.TestCase):
    def test_converts_legacy_gurmukhi_examples(self) -> None:
        cases = [
            ("guirAweI idvs sRI gurU hirrwie swihb jI", "ਗੁਰਿਆਈ ਦਿਵਸ ਸ੍ਰੀ ਗੁਰੂ ਹਰਿਰਾਇ ਸਾਹਿਬ ਜੀ"),
            ("cwbIAW dw morcw (sRI AMimRqsr)", "ਚਾਬੀਆਂ ਦਾ ਮੋਰਚਾ (ਸ੍ਰੀ ਅੰਮ੍ਰਿਤਸਰ)"),
            ("joqI-joiq idvs sRI gurU hirikRSn swihb jI", "ਜੋਤੀ-ਜੋਤਿ ਦਿਵਸ ਸ੍ਰੀ ਗੁਰੂ ਹਰਿਕ੍ਰਿਸ਼ਨ ਸਾਹਿਬ ਜੀ"),
            ("^wlsw swjxw idvs (vYswKI)", "ਖ਼ਾਲਸਾ ਸਾਜਣਾ ਦਿਵਸ (ਵੈਸਾਖੀ)"),
        ]
        for legacy, expected in cases:
            with self.subTest(legacy=legacy):
                self.assertEqual(check_sgpc.legacy_to_unicode(legacy), expected)

    def test_anniversary_count_uses_sgpc_value_or_omits(self) -> None:
        names = _sample_names()
        for legacy, expected_en, expected_pa in (
            (
                "jnm idhwVw Bgq rivdws jI (650 swlw)",
                "Birth Anniversary of Bhagat Ravidas Ji (650 years)",
                "ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ (੬੫੦ ਸਾਲਾ)",
            ),
            (
                "jnm idhwVw Bgq rivdws jI (651 swlw)",
                "Birth Anniversary of Bhagat Ravidas Ji (651 years)",
                "ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ (੬੫੧ ਸਾਲਾ)",
            ),
            (
                "jnm idhwVw Bgq rivdws jI",
                "Birth Anniversary of Bhagat Ravidas Ji",
                "ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ",
            ),
        ):
            parsed = _make_parsed(
                extra_events=[
                    check_sgpc.RawListEvent("P`gx", 1, 1, legacy, check_sgpc.legacy_to_unicode(legacy))
                ]
            )
            draft, _, _ = check_sgpc.build_calendar_events(parsed, names)
            ev = [e for e in draft["events"] if e["id"] == "558-janam-bhagat-ravidas"][0]
            self.assertEqual(ev["title"]["en"], expected_en)
            self.assertEqual(ev["title"]["pa"], expected_pa)


class DateAndConfidenceTests(unittest.TestCase):
    def test_parse_month_quadrant_maps_leap_day(self) -> None:
        cols = {6: 100.0, 0: 150.0, 1: 200.0, 2: 250.0, 3: 300.0, 4: 350.0, 5: 400.0}
        items = [
            check_sgpc.TextItem(250.0, 500.0, 28.0, "P`gx"),
            check_sgpc.TextItem(100.0, 500.0, 24.0, "PrvrI-"),
            check_sgpc.TextItem(170.0, 500.0, 22.0, "28"),
            check_sgpc.TextItem(320.0, 500.0, 24.0, "mwrc-"),
            check_sgpc.TextItem(390.0, 500.0, 22.0, "28"),
        ]
        start = datetime.date(2028, 2, 13)
        gnames = {2: "PrvrI", 3: "mwrc"}
        for dn in range(1, 30):
            gd = start + datetime.timedelta(days=dn - 1)
            cx = cols[gd.weekday()]
            ry = 450.0 - ((dn - 1) // 7) * 50.0
            items.append(check_sgpc.TextItem(cx, ry, 26.0, str(dn)))
            items.append(check_sgpc.TextItem(cx, ry - 12.0, 11.0, f"{gd.day} {gnames[gd.month]}"))
        _, days, wc = check_sgpc._parse_month_quadrant(items, cols, 2027, 2028)
        self.assertEqual(wc, 29)
        self.assertEqual(days[17].gregorian_date, datetime.date(2028, 2, 29))

    def test_requires_12_or_13_masya_and_puranmashi(self) -> None:
        # Mock PdfReader with 3 pages returning a parsed grid with only 10 masya
        real_pdf = Path(__file__).resolve().parents[2] / ".tmp-calendar" / "cal.pdf"
        if not real_pdf.is_file():
            self.skipTest(".tmp-calendar/cal.pdf not present")
        # Patch TITHI_15_RE to skip vdI matches so masya count drops below 12
        with mock.patch.object(check_sgpc, "TITHI_15_RE", check_sgpc.re.compile(r"(sudI)\s+15\b")):
            with self.assertRaises(check_sgpc.LowConfidenceError) as ctx:
                check_sgpc.parse_sgpc_pdf(real_pdf)
            self.assertIn("Masya", str(ctx.exception))


class ReportAndWorkflowTests(unittest.TestCase):
    def test_days_left_phrasing(self) -> None:
        self.assertEqual(check_sgpc.format_days_left(10), "10 days left")
        self.assertEqual(check_sgpc.format_days_left(1), "1 day left")
        self.assertEqual(check_sgpc.format_days_left(0), "last day today")
        self.assertEqual(check_sgpc.format_days_left(-1), "ended 1 day ago")
        self.assertEqual(check_sgpc.format_days_left(-6), "ended 6 days ago")

    def test_code_fence_and_issue_body_limits(self) -> None:
        fence = check_sgpc.make_code_fence("has ``` and ~ and ```` here")
        self.assertEqual(fence, "`````")
        with tempfile.TemporaryDirectory() as tmp:
            draft = Path(tmp) / "sgpc-559.json"
            draft.write_text('{"x": "```~"}', encoding="utf-8")
            body = check_sgpc.build_issue_body("## Report", draft, max_chars=60_000)
            self.assertIn("````json", body)
            self.assertIn("Draft JSON (sgpc-559.json)", body)

            # Too big with draft -> drops draft, mentions artifact
            draft.write_text("a" * 65_000, encoding="utf-8")
            body_no_draft = check_sgpc.build_issue_body("## Report", draft, max_chars=60_000)
            self.assertLessEqual(len(body_no_draft), 60_000)
            self.assertIn("artifact", body_no_draft)

            # Report alone too big inside a code fence -> truncated and fence closed
            big_report = "## Title\n\n````\n" + ("r" * 70_000) + "\n````\n"
            body_cut = check_sgpc.build_issue_body(big_report, None, max_chars=60_000)
            self.assertLessEqual(len(body_cut), 60_000)
            self.assertIn("truncated", body_cut.lower())
            self.assertEqual(check_sgpc._close_unclosed_fence(body_cut), "")

    def test_valid_to_and_meta_differences_trigger_dates_changed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            parsed = _make_parsed(samvat=558, valid_to=datetime.date(2027, 3, 14))
            draft, _, _ = check_sgpc.build_calendar_events(parsed, _sample_names())
            # Break validTo (too early) and flip notify + title.en on one event
            broken = json.loads(json.dumps(draft))
            broken["validTo"] = "2027-03-10"
            for ev in broken["events"]:
                if ev["id"] == "558-maghi-muktsar":
                    ev["notify"] = False
                    ev["type"] = "gurpurab"
                    ev["title"]["en"] = "Old Title"
            cal_dir, out_dir = _write_temp_cal_and_names(
                tmp_path, valid_to=broken["validTo"], events=broken["events"]
            )
            pdf_path = tmp_path / "fake.pdf"
            pdf_path.write_bytes(b"%PDF-1.4")
            with mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=parsed):
                rc = check_sgpc.main(
                    ["--pdf", str(pdf_path), "--today", "2027-01-01", "--out", str(out_dir), "--calendar-dir", str(cal_dir)]
                )
            self.assertEqual(rc, 0)
            res = json.loads((out_dir / "result.json").read_text(encoding="utf-8"))
            self.assertEqual(res["status"], check_sgpc.STATUS_DATES_CHANGED)
            self.assertEqual(res["valid_to"], "2027-03-14")
            rep = (out_dir / "report.md").read_text(encoding="utf-8")
            self.assertIn(
                "- **Current calendar:** Samvat 558 (validTo `2027-03-10`, SGPC says `2027-03-14`, **72 days left**)",
                rep,
            )
            self.assertIn("`validTo`", rep)
            self.assertIn("Text or setting differences", rep)
            self.assertIn("`notify`", rep)
            self.assertIn("`type`", rep)
            self.assertIn("`title.en`", rep)
            self.assertTrue((out_dir / "sgpc-558.json").exists())

    def test_broken_names_or_calendar_json_return_could_not_check(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cal_dir = tmp_path / "cal"
            out_cal = tmp_path / "out_cal"
            out_names = tmp_path / "out_names"
            cal_dir.mkdir()
            (cal_dir / "sgpc-558.json").write_text("{broken json", encoding="utf-8")
            (cal_dir / "names.json").write_text('{"schema":1,"excluded":[],"entries":[]}', encoding="utf-8")

            rc1 = check_sgpc.main(
                ["--today", "2027-01-01", "--out", str(out_cal), "--calendar-dir", str(cal_dir)]
            )
            self.assertEqual(rc1, 2)
            res1 = json.loads((out_cal / "result.json").read_text(encoding="utf-8"))
            self.assertEqual(res1["status"], check_sgpc.STATUS_COULD_NOT_CHECK)
            self.assertIsNone(res1["current_samvat"])
            self.assertEqual(res1["valid_to"], "")
            self.assertTrue((out_cal / "report.md").exists())

            (cal_dir / "sgpc-558.json").write_text(
                json.dumps({"schema": 1, "samvat": 558, "validTo": "2027-03-14", "events": []}),
                encoding="utf-8",
            )
            (cal_dir / "names.json").write_text("{broken names", encoding="utf-8")
            rc2 = check_sgpc.main(
                ["--today", "2027-01-01", "--out", str(out_names), "--calendar-dir", str(cal_dir)]
            )
            self.assertEqual(rc2, 2)
            res2 = json.loads((out_names / "result.json").read_text(encoding="utf-8"))
            self.assertEqual(res2["status"], check_sgpc.STATUS_COULD_NOT_CHECK)
            self.assertEqual(res2["current_samvat"], 558)
            self.assertTrue((out_names / "report.md").exists())

    def test_unknown_event_report_contains_ai_message_with_legacy_text(self) -> None:
        meta = [
            {
                "id": "558-unknown-12345678",
                "date": "2027-01-15",
                "pa": "ਨਵਾਂ ਦਿਹਾੜਾ",
                "legacy": "nvW` idhwVw~",
            }
        ]
        report = check_sgpc.build_report(
            status=check_sgpc.STATUS_NEW_CALENDAR,
            today=datetime.date(2027, 1, 1),
            current_samvat=558,
            valid_to="2027-03-14",
            pdf_source="https://sgpc.net/a.pdf",
            pdf_samvat=559,
            unknown_meta=meta,
        )
        self.assertIn("Message to paste into an AI (optional)", report)
        self.assertIn("Check every date and name against the SGPC PDF before importing.", report)
        self.assertIn("nvW` idhwVw~", report)
        self.assertIn("Do not guess", report)

    def test_unreadable_pdf_ai_message_handles_text_and_empty_text(self) -> None:
        r_with_text = check_sgpc.build_report(
            status=check_sgpc.STATUS_COULD_NOT_CHECK,
            today=datetime.date(2027, 1, 1),
            current_samvat=558,
            valid_to="2027-03-14",
            pdf_source="https://sgpc.net/bad.pdf",
            reason="bad layout",
            pdf_unreadable=True,
            extracted_text="x" * 20_000,
        )
        self.assertIn("validTo is the LAST day of the calendar year, inclusive", r_with_text)
        self.assertIn("Allowed type values:", r_with_text)
        self.assertIn("[Truncated]", r_with_text)

        r_empty = check_sgpc.build_report(
            status=check_sgpc.STATUS_COULD_NOT_CHECK,
            today=datetime.date(2027, 1, 1),
            current_samvat=558,
            valid_to="2027-03-14",
            pdf_source="https://sgpc.net/scan.pdf",
            reason="no text",
            pdf_unreadable=True,
            extracted_text="",
        )
        self.assertIn("attach the SGPC PDF", r_empty)

    def test_calendar_ends_soon_status_and_unexpected_exception(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cal_dir, out_dir = _write_temp_cal_and_names(tmp_path, valid_to="2027-03-14")
            pdf_path = tmp_path / "fake.pdf"
            pdf_path.write_bytes(b"%PDF-1.4")
            parsed = _make_parsed(samvat=558, valid_to=datetime.date(2027, 3, 14))
            # Build matching events for window
            draft, _, _ = check_sgpc.build_calendar_events(parsed, _sample_names())
            (cal_dir / "sgpc-558.json").write_text(json.dumps(draft), encoding="utf-8")

            with mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=parsed):
                rc = check_sgpc.main(
                    ["--pdf", str(pdf_path), "--today", "2027-02-12", "--out", str(out_dir), "--calendar-dir", str(cal_dir)]
                )
                self.assertEqual(rc, 0)
                res = json.loads((out_dir / "result.json").read_text(encoding="utf-8"))
                self.assertEqual(res["status"], check_sgpc.STATUS_CALENDAR_ENDS_SOON)

                rc2 = check_sgpc.main(
                    ["--pdf", str(pdf_path), "--today", "2027-03-20", "--out", str(out_dir), "--calendar-dir", str(cal_dir)]
                )
                self.assertEqual(rc2, 0)
                rep2 = (out_dir / "report.md").read_text(encoding="utf-8")
                self.assertIn("ended 6 days ago", rep2)

            # Unexpected exception -> Could not check, exit 2, no draft
            out_err = tmp_path / "out_err"
            with mock.patch.object(check_sgpc, "parse_sgpc_pdf", side_effect=ZeroDivisionError("boom")):
                rc3 = check_sgpc.main(
                    ["--pdf", str(pdf_path), "--today", "2027-01-01", "--out", str(out_err), "--calendar-dir", str(cal_dir)]
                )
            self.assertEqual(rc3, 2)
            self.assertTrue((out_err / "report.md").exists())
            res3 = json.loads((out_err / "result.json").read_text(encoding="utf-8"))
            self.assertEqual(res3["status"], check_sgpc.STATUS_COULD_NOT_CHECK)
            self.assertIn("ZeroDivisionError", res3["reason"])
            self.assertEqual(list(out_err.glob("sgpc-*.json")), [])

    def test_compare_and_warnings_keep_status(self) -> None:
        report = check_sgpc.build_report(
            status=check_sgpc.STATUS_DATES_CHANGED,
            today=datetime.date(2027, 3, 14),
            current_samvat=558,
            valid_to="2027-03-14",
            pdf_source="https://sgpc.net/a.pdf",
            pdf_samvat=558,
            diffs={"changed": [{"id": "558-x", "current_date": "2027-03-14", "sgpc_date": "2027-03-13", "title": "X"}], "missing": [], "extra": []},
        )
        self.assertIn("SGPC calendar check: Dates changed", report)
        self.assertIn("last day today", report)
        self.assertIn("Warning:", report)

    def test_main_new_samvat_writes_draft(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cal_dir, out_dir = _write_temp_cal_and_names(tmp_path)
            pdf_path = tmp_path / "fake.pdf"
            pdf_path.write_bytes(b"%PDF-1.4")
            parsed_559 = _make_parsed(samvat=559, valid_to=datetime.date(2028, 3, 13))
            with mock.patch.object(check_sgpc, "parse_sgpc_pdf", return_value=parsed_559):
                rc = check_sgpc.main(
                    ["--pdf", str(pdf_path), "--today", "2027-03-01", "--out", str(out_dir), "--calendar-dir", str(cal_dir)]
                )
            self.assertEqual(rc, 0)
            res = json.loads((out_dir / "result.json").read_text(encoding="utf-8"))
            self.assertEqual(res["status"], check_sgpc.STATUS_NEW_CALENDAR)
            self.assertTrue((out_dir / "sgpc-559.json").exists())


if __name__ == "__main__":
    unittest.main()
