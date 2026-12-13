# export.py
# Description:
#   Export program for csv files to move files from the instrument to whichever drive is
#   being used to store reading data.

import csv
import ctypes
import os
from datetime import datetime

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Image, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle


# Where to look for removable/USB drives on Linux (Raspberry Pi). Windows is
# handled separately via scan_windows_usb_dirs() since drive letters work
# completely differently there.
SCAN_ROOTS = ["/media", "/mnt", "/run/media"]
# Column headers written to (and expected when reading back) each CSV
# group — must stay in the same order as the row values written in
# export_csv() and read in parse_csv().
READING_COLUMNS = ["Time", "Temp (\u00b0C)", "pH", "ORP (mV)", "TDS (ppm)", "Conductivity (\u00b5S/cm)"]


def scan_usb_dirs():
    """Return a list of writable removable-drive directories the app can
    export to. Dispatches to the Windows-specific scan when not on Linux."""
    if os.name == "nt":
        return scan_windows_usb_dirs()

    paths = []
    for root in SCAN_ROOTS:
        if not os.path.isdir(root):
            continue
        for entry in os.scandir(root):
            if not entry.is_dir():
                continue
            if root in ["/media", "/run/media"]:
                # These roots hold one subfolder PER MOUNTED DRIVE (e.g.
                # /media/pi/MY_USB), so descend one more level to find the
                # actual drive folders.
                for sub in os.scandir(entry.path):
                    if sub.is_dir() and os.access(sub.path, os.W_OK):
                        paths.append(sub.path)
            elif os.access(entry.path, os.W_OK):
                # /mnt entries are typically mount points themselves, not
                # containers of mount points, so use them directly.
                paths.append(entry.path)
    return paths


def scan_windows_usb_dirs():
    """Windows equivalent of scan_usb_dirs(): walk all 26 possible drive
    letters and keep the ones that are removable (DRIVE_REMOVABLE == 2) and
    writable."""
    drives = []
    bitmask = ctypes.windll.kernel32.GetLogicalDrives()
    for i in range(26):
        if bitmask & (1 << i):
            root = f"{chr(65 + i)}:\\"
            if ctypes.windll.kernel32.GetDriveTypeW(root) == 2 and os.access(root, os.W_OK):
                drives.append(root)
    return drives


def drive_name(path):
    """Friendly display name for a drive path, e.g. "/media/pi/MY_USB" ->
    "MY_USB". Windows drive roots like "E:\\" have no basename, so fall back
    to the path itself (minus trailing slash) in that case."""
    name = os.path.basename(os.path.normpath(path))
    if not name and os.name == "nt":
        return path.rstrip("\\/")
    return name


def detect_usb_drives():
    """List of {"name", "path"} dicts for every writable removable drive
    currently attached — used by the export screen's drive picker."""
    return [{"name": drive_name(path), "path": path} for path in scan_usb_dirs()]


def find_csv_files():
    """Scan every attached USB drive for .csv files (previous exports) and
    summarize each one, so the import screen can show a pick-list with
    row counts and latest-reading dates without the user having to open
    each file first."""
    files = []
    for drive_path in scan_usb_dirs():
        try:
            for entry in os.scandir(drive_path):
                if entry.is_file() and entry.name.lower().endswith(".csv"):
                    summary = csv_summary(entry.path)
                    files.append({
                        "name": entry.name,
                        "path": entry.path,
                        "drive": drive_name(drive_path),
                        "count": summary["count"],
                        "latest": summary["latest"],
                    })
        except OSError:
            # Drive could be removed/unreadable mid-scan — skip it rather
            # than aborting the whole USB scan.
            pass
    return files


def csv_summary(path):
    """Quick stats about a CSV file for display in the picker: how many
    reading rows it contains and the most recent reading timestamp. Any
    parse failure (e.g. not one of our export files) is treated as an
    empty file rather than raised, since this only feeds a preview list."""
    try:
        rows = parse_csv(path)
    except Exception:
        return {"count": 0, "latest": ""}
    timestamps = [row["timestamp"] for row in rows if row.get("timestamp")]
    return {
        "count": len(rows),
        "latest": max(timestamps) if timestamps else "",
    }


def parse_csv(path):
    """Reads back a CSV in the settlement/location/date grouped format
    export_csv() writes: settlement, location, date, a column header row,
    then reading lines. Doesn't strictly require the blank line between
    groups (in case a file's been hand-edited in Excel) — a reading line
    always has 6 columns with a ':' in the time column, so encountering
    one right after another group's readings is enough to tell a new
    header block has started."""
    rows = []
    with open(path, newline="") as f:
        all_lines = list(csv.reader(f))

    # Header fields carried forward for whichever group is currently being
    # read, and small state machine tracking position within a group's
    # 3-line header (settlement / location / date) plus the column-header row.
    settlement, location, date = "", "", ""
    header_lines_seen = 0
    seen_reading_in_group = False

    for line in all_lines:
        if not line or all((cell or "").strip() == "" for cell in line):
            # Blank line: explicit group separator. Reset so the next
            # non-blank line is treated as the start of a new header block.
            header_lines_seen = 0
            seen_reading_in_group = False
            continue

        # A reading line always has all 6 data columns and a time value
        # like "14:30:00" in the first column — that's enough to
        # distinguish it from a header line without needing the blank
        # separator to be present.
        is_reading_line = len(line) >= 6 and ":" in (line[0] or "")

        if is_reading_line:
            timestamp = f"{date} {line[0].strip()}".strip() if date else line[0].strip()
            rows.append({
                "timestamp": timestamp,
                "label": clean_text(settlement),
                "location": clean_text(location),
                "temp_c": to_float(line[1]),
                "ph": to_float(line[2]),
                "orp_mv": to_float(line[3]),
                "tds_ppm": to_float(line[4]),
                "conductivity_us_cm": to_float(line[5]),
            })
            seen_reading_in_group = True
            continue

        # Non-reading, non-blank line: part of a settlement/location/date/
        # column-header block. If we already saw reading lines since the
        # last header, this must be the *next* group's header starting.
        if seen_reading_in_group:
            header_lines_seen = 0
            seen_reading_in_group = False

        # header_lines_seen: 0=settlement, 1=location, 2=date,
        # 3=column header row (e.g. "Time, Temp (°C), pH, ...") — skip it,
        # nothing to store.
        if header_lines_seen == 0:
            settlement = (line[0] or "").strip()
        elif header_lines_seen == 1:
            location = (line[0] or "").strip()
        elif header_lines_seen == 2:
            date = (line[0] or "").strip()
        header_lines_seen += 1

    return rows


def export_csv(rows, dest_dir):
    """Writes readings grouped by settlement, then location, then date —
    each group gets a 3-line header (settlement / location / date), a
    column header row, then one line per reading: time, temp, pH, ORP,
    TDS, conductivity. Groups are separated by a blank line."""
    path = os.path.join(dest_dir, filename("csv"))
    with open(path, "w", newline="") as f:
        writer = csv.writer(f)
        for i, (settlement, location, date, group) in enumerate(group_rows(rows)):
            if i > 0:
                # Blank line between groups (but not before the first one).
                writer.writerow([])
            writer.writerow([settlement])
            writer.writerow([location])
            writer.writerow([date])
            writer.writerow(READING_COLUMNS)
            for row in group:
                writer.writerow([
                    time_of(row.get("timestamp")),
                    fmt_num(row.get("temp_c"), 1),
                    fmt_num(row.get("ph"), 2),
                    fmt_num(row.get("orp_mv"), 0),
                    fmt_num(row.get("tds_ppm"), 0),
                    fmt_num(row.get("conductivity_us_cm"), 0),
                ])
    return path


def group_rows(rows):
    """Groups rows by (settlement, location, date). Groups appear in the
    order they're first encountered (readings come in most-recent-first
    from the database, so that's most-recent-group-first, matching the
    rest of the app); rows within a group are sorted chronologically so
    a group reads top-to-bottom like a normal field log."""
    groups = {}
    order = []  # preserves first-seen order of each (settlement, location, date) key
    for row in rows:
        settlement = row.get("label") or ""
        location = row.get("location") or ""
        date = date_of(row.get("timestamp"))
        key = (settlement, location, date)
        if key not in groups:
            groups[key] = []
            order.append(key)
        groups[key].append(row)

    result = []
    for (s, l, d) in order:
        # Sort each group's rows oldest-to-newest, independent of the
        # newest-first order they arrived in.
        group = sorted(groups[(s, l, d)], key=lambda r: r.get("timestamp") or "")
        result.append((s, l, d, group))
    return result


def date_of(timestamp):
    """'2026-08-02 14:30:00' or '2026-08-02T14:30:00' -> '2026-08-02'"""
    if not timestamp:
        return ""
    return timestamp.split("T")[0].split(" ")[0]


def time_of(timestamp):
    """'2026-08-02 14:30:00' or '2026-08-02T14:30:00' -> '14:30:00'"""
    if not timestamp:
        return ""
    rest = timestamp.split("T", 1) if "T" in timestamp else timestamp.split(" ", 1)
    return rest[1] if len(rest) > 1 else ""


def fmt_num(value, decimals):
    """Format a numeric reading to a fixed number of decimals for CSV
    output, or an empty string if the value is missing (None)."""
    if value is None:
        return ""
    return f"{value:.{decimals}f}"


def export_pdf(rows, dest_dir, logo_path="assets/Kellermann_Foundation_Logo_green_clean.png"):
    """Build a landscape A4 PDF report: a header with the foundation logo
    and today's date, a title, and a color-coded table of all the given
    readings."""
    path = os.path.join(dest_dir, filename("pdf"))
    doc = SimpleDocTemplate(
        path,
        pagesize=landscape(A4),
        leftMargin=15 * mm,
        rightMargin=15 * mm,
        topMargin=15 * mm,
        bottomMargin=15 * mm,
    )

    styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "title", parent=styles["Normal"], fontSize=18,
        fontName="Helvetica-Bold", textColor=colors.HexColor("#2d3436"),
    )
    subtitle_style = ParagraphStyle(
        "subtitle", parent=styles["Normal"], fontSize=14,
        textColor=colors.HexColor("#2d3436"),
    )
    date_style = ParagraphStyle(
        "date", parent=styles["Normal"], fontSize=12,
        textColor=colors.HexColor("#636e72"), alignment=2,  # alignment=2 = right-aligned
    )

    logo = logo_image(logo_path)
    # Three-column header row: logo | title | date, laid out as a borderless
    # table so the three pieces align on the same baseline.
    header = Table(
        [[logo, Paragraph("Kellermann Foundation", title_style),
          Paragraph(datetime.now().strftime("%Y-%m-%d"), date_style)]],
        colWidths=[70, None, 120],
    )
    header.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE")]))

    elements = [
        header,
        Spacer(1, 4),
        # Empty first/third cells here just mirror the header's column
        # widths so "Water Quality Report" lines up under the title above it.
        Table([["", Paragraph("Water Quality Report", subtitle_style), ""]], colWidths=[70, None, 120]),
        Spacer(1, 12),
        readings_table(rows),
    ]
    doc.build(elements)
    return path


def logo_image(path):
    """Load the foundation logo and scale it to fit within a 64x40 box
    while preserving aspect ratio. Returns an empty string (renders as
    nothing) if the logo file isn't present, so a missing asset doesn't
    break PDF generation."""
    if not os.path.exists(path):
        return ""
    image = Image(path)
    scale = min(40 / image.imageHeight, 64 / image.imageWidth)
    image.drawWidth = image.imageWidth * scale
    image.drawHeight = image.imageHeight * scale
    return image


def readings_table(rows):
    """Build the main reportlab Table of readings, with a dark header row,
    zebra-striped body rows, and per-cell background coloring for values
    that fall outside the ideal/warning/danger ranges."""
    table_rows = [["Timestamp", "Label", "Location", "Temp (deg C)", "pH", "ORP (mV)", "TDS (ppm)", "Conductivity (uS/cm)"]]
    for row in rows:
        table_rows.append([
            row.get("timestamp", ""),
            row.get("label") or "",
            row.get("location") or "",
            "" if row.get("temp_c") is None else f"{row['temp_c']:.1f}",
            "" if row.get("ph") is None else f"{row['ph']:.2f}",
            "" if row.get("orp_mv") is None else f"{row['orp_mv']:.0f}",
            "" if row.get("tds_ppm") is None else f"{row['tds_ppm']:.0f}",
            "" if row.get("conductivity_us_cm") is None else f"{row['conductivity_us_cm']:.0f}",
        ])

    style = [
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#2d3436")),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("FONTSIZE", (0, 0), (-1, -1), 10),
        ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#b2bec3")),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#f5f7fa")]),
    ]

    # Conductivity has no threshold of its own (it's a direct derivative of
    # the TDS reading), so it isn't included in the classifiers/coloring pass
    # below — same treatment as the History screens.
    classifiers = [classify_temp, classify_ph, classify_orp, classify_tds]
    keys = ["temp_c", "ph", "orp_mv", "tds_ppm"]
    for row_number, row in enumerate(rows, start=1):
        # Columns 3-6 are Temp/pH/ORP/TDS in the table_rows layout above;
        # row_number is offset by 1 to skip past the header row.
        for col, key, classify in zip([3, 4, 5, 6], keys, classifiers):
            status = classify(row.get(key))
            if status:
                style.append(("BACKGROUND", (col, row_number), (col, row_number), status_color(status)))

    table = Table(table_rows, colWidths=[115, 85, 85, 60, 45, 60, 55, 85], repeatRows=1)
    table.setStyle(TableStyle(style))
    return table


def filename(ext):
    """Timestamped export filename, e.g. "readings_2026-08-02_143005.csv",
    so repeated exports never collide/overwrite each other."""
    return f"readings_{datetime.now().strftime('%Y-%m-%d_%H%M%S')}.{ext}"


def clean_text(value):
    """Trim whitespace and normalize an empty result to None, so blank
    settlement/location fields read back from CSV are stored as NULL
    rather than empty strings."""
    text = (value or "").strip()
    return text or None


def to_float(value):
    """Best-effort string -> float conversion for CSV cell values.
    Returns None for missing/blank/unparseable values instead of raising,
    since imported files may have gaps or hand-edited cells."""
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    try:
        return float(text)
    except ValueError:
        return None


def status_color(status):
    """Map a classify_*() status string to the PDF table's highlight color."""
    return {
        "ideal": colors.HexColor("#c8f7d4"),
        "warning": colors.HexColor("#ffe9a8"),
        "danger": colors.HexColor("#ffc9c9"),
    }[status]


# ---------------------------------------------------------------------------
# Value classifiers for PDF cell coloring. Each takes a reading value and
# returns "ideal", "warning", "danger", or None (no reading taken).
# Thresholds represent rough drinking-water-quality guidance, not a formal
# regulatory standard.
# ---------------------------------------------------------------------------

def classify_temp(value):
    if value is None:
        return None
    if value < 0 or value > 32:
        return "danger"
    if value < 10 or value > 22:
        return "warning"
    return "ideal"


def classify_ph(value):
    if value is None:
        return None
    if value < 4 or value > 10:
        return "danger"
    if value < 6.5 or value > 8.5:
        return "warning"
    return "ideal"


def classify_orp(value):
    if value is None:
        return None
    if value < 200:
        return "danger"
    if value < 650:
        return "warning"
    return "ideal"


def classify_tds(value):
    if value is None:
        return None
    if value > 2500:
        return "danger"
    if value > 1500 or value < 50:
        return "warning"
    return "ideal"