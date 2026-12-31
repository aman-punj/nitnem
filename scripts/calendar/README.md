# SGPC Calendar Check

Checks our Sikh calendar JSON (`shared/calendar/sgpc-*.json`) against SGPC's official Nanakshahi PDF. Uses plain Python and `pypdf` only (no AI, no API keys, no Firebase). `validTo` is the **last day** of the calendar, inclusive.

## Run by hand

```bash
python3 -m venv .venv && .venv/bin/pip install -r scripts/calendar/requirements.txt
# Live check against sgpc.net
.venv/bin/python scripts/calendar/check_sgpc.py --out out
# Offline check with a downloaded PDF
.venv/bin/python scripts/calendar/check_sgpc.py --pdf path/to/cal.pdf --today 2027-01-01 --out out
# Unit tests
python3 -m unittest scripts/calendar/test_check_sgpc.py
```

## GitHub Actions schedule

- Runs only once this workflow is on `main`.
- GitHub pauses scheduled jobs in public repositories after 60 days without activity. To turn it back on: open the **Actions** tab, select **SGPC Calendar Check**, and click **Enable workflow**.

## When a GitHub issue opens

- **Calendar ends soon:** Fewer than 46 days remain (or the calendar ended) and SGPC has not posted the next year yet. Keep checking `sgpc.net`.
- **Dates changed:** Review the diff table and draft JSON, then update `shared/calendar/sgpc-<samvat>.json` and import in the admin panel if confirmed.
- **New calendar ready:** Download the draft artifact, fill in any blank `title.en` entries (and add them to `shared/calendar/names.json`), verify every date against SGPC's PDF, then save and import.
- **Could not check:** Read the reason in the issue and check `sgpc.net` manually. If you use the optional AI message block, verify every date and name against the PDF before importing.
