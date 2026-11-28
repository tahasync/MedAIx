"""Run a local OCR and SciSpaCy pass over a Train/Test scan dataset.

The supplied image folders have no paired ground-truth transcripts, so this
reports coverage, layout classes, runtime, and UAN false-marker checks. It
does not claim OCR accuracy. No source text, names, result values, or images
are written to disk or printed.

Run from api/: ``.venv/Scripts/python scripts/evaluate_scan_dataset.py <root>``.
"""

from __future__ import annotations

import argparse
import re
import statistics
import sys
import time
from collections import Counter
from pathlib import Path
from typing import Any

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from ocr import OcrLanguage, extract_text  # noqa: E402
from simplify import simplify_text  # noqa: E402
from trends import guess_panel_title, parse_lab_values  # noqa: E402

_UAN_LABEL = re.compile(r"\bu\.?\s*a\.?\s*n\.?\b", re.IGNORECASE)
_UAN_MARKER = re.compile(r"\bu[\s._-]*a[\s._-]*n\b", re.IGNORECASE)


def _evaluate_split(root: Path, split: str) -> dict[str, Any]:
    paths = sorted((root / split).glob("*.jpg"))
    confidence: list[float] = []
    elapsed: list[float] = []
    marker_counts: Counter[str] = Counter()
    panel_counts: Counter[str] = Counter()
    ocr_nonempty = 0
    reports_with_values = 0
    nlp_completed = 0
    uan_seen = 0
    uan_false_markers = 0
    failures: Counter[str] = Counter()

    for path in paths:
        try:
            with Image.open(path) as image:
                started = time.perf_counter()
                result = extract_text(image.copy(), OcrLanguage.ENGLISH)
                elapsed.append(time.perf_counter() - started)
            confidence.append(float(result.confidence))
            text = result.text or ""
            if text.strip():
                ocr_nonempty += 1
            values = parse_lab_values(text)
            if values:
                reports_with_values += 1
            marker_counts.update(value.marker for value in values)
            panel_counts[guess_panel_title(text, values)] += 1
            if any(_UAN_LABEL.search(line) for line in text.splitlines()):
                uan_seen += 1
            # Match the standalone footer abbreviation only. A substring
            # check falsely classified ordinary analyte words like
            # "quantitative" as UAN markers.
            if any(_UAN_MARKER.search(value.marker) for value in values):
                uan_false_markers += 1
            simplify_text(text)
            nlp_completed += 1
        except Exception as error:  # aggregate type only; never print OCR text
            failures[type(error).__name__] += 1

    return {
        "images": len(paths),
        "ocr_nonempty": ocr_nonempty,
        "reports_with_parsed_values": reports_with_values,
        "sci_spacy_simplifications_completed": nlp_completed,
        "median_ocr_confidence": round(statistics.median(confidence), 2) if confidence else None,
        "median_ocr_seconds": round(statistics.median(elapsed), 3) if elapsed else None,
        "panel_counts": dict(sorted(panel_counts.items())),
        "top_markers": marker_counts.most_common(20),
        "reports_containing_uan_label": uan_seen,
        "uan_markers_emitted": uan_false_markers,
        "failures_by_type": dict(failures),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dataset_root", type=Path)
    args = parser.parse_args()
    root = args.dataset_root.expanduser().resolve()
    if not all((root / split).is_dir() for split in ("Train", "Test")):
        parser.error("dataset_root must contain Train/ and Test/ image folders")

    import json

    print(json.dumps({split: _evaluate_split(root, split) for split in ("Train", "Test")}, indent=2))
    print("No ground-truth transcripts were supplied; these are coverage metrics, not OCR accuracy.")


if __name__ == "__main__":
    main()
