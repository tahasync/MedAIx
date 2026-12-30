"""Term sets for the Sprint 2 simplification check.

Each case is one report phrase. The expected fragment must appear after
replacement, and any lab number in the phrase must survive unchanged. The
later cases come from real Egyptian lab-report photos (CBC indices, the
white-cell differential, lipid and liver panels, urine and stool exams).
"""

import pytest

import simplify as simplify_module


def test_matched_term_details_report_glossary_terms_and_preserve_source_values() -> None:
    text = "Hemoglobin 14.8 g/dL (reference 12.0-13.5)"
    details = simplify_module.matched_term_details(text)
    assert {item["original_term"].lower() for item in details} >= {"hemoglobin", "g/dl"}
    assert all({"original_term", "plain_language", "category"} <= item.keys() for item in details)
    assert "14.8 g/dL" in text and "12.0-13.5" in text


@pytest.mark.parametrize(
    ("source", "expected"),
    [
        (
            "CBC Report\nHemoglobin 14.8 g/dL 12.0 - 17.5\nMCV 86 fL 75 - 85",
            [
                "14.8 g/dL (reported range: 12.0–17.5) — within the printed range",
                "86 fL (reported range: 75–85) — above the printed range",
            ],
        ),
        (
            "Lipid profile\nGlucose 98 mg/dL 70 - 100",
            ["98 mg/dL (reported range: 70–100) — within the printed range"],
        ),
    ],
)
def test_structured_summary_retains_measurements_and_printed_ranges(
    source: str, expected: list[str]
) -> None:
    details = simplify_module.matched_term_details(source)
    summary = simplify_module.simplify_text(source).simplified_text
    for measurement in expected:
        assert measurement in summary
    assert all("original_term" in term for term in details)


def test_simplifier_loads_only_the_needed_scipacy_components() -> None:
    assert simplify_module._NLP.meta["name"] == "core_sci_sm"
    assert "parser" in simplify_module._NLP.pipe_names
    assert "ner" not in simplify_module._NLP.pipe_names

_TERM_SETS = [
    ("Leukocytes 11.2", "white blood cells (fight infection)", "11.2"),
    ("Erythrocytes 4.8", "red blood cells (carry oxygen)", "4.8"),
    ("Thrombocytes 245", "platelets (help blood clot)", "245"),
    ("Haemoglobin 14.2 g/dL", "carries oxygen", "14.2"),
    ("Hematocrit 42", "share of your blood", "42"),
    ("Glucose 98 mg/dL", "blood sugar", "98"),
    ("Cholesterol was elevated", "higher than normal", None),
    ("Creatinine 1.1", "kidney-waste marker", "1.1"),
    ("Sodium 140 mmol/L", "a salt in your blood", "140"),
    ("Potassium is decreased", "lower than normal", None),
    ("Fasting specimen", "measured after not eating", None),
    ("Result negative", "not detected", None),
    ("MCV 87.5 fL", "average size of your red blood cells", "87.5"),
    ("MCHC 33.5 g/dL", "how concentrated the hemoglobin", "33.5"),
    ("Lymphocytes 29 %", "fight viruses", "29"),
    ("Segmented 60 %", "mature neutrophils", "60"),
    ("LDL 80 mg/dL", '"bad" cholesterol', "80"),
    ("SGPT (ALT) 32 U/L", "liver enzyme", "32"),
    ("Ferritin in Serum 53.0 ng/mL", "stored iron", "53.0"),
    ("Pus Cells 5-6 /HPF", "many can mean infection", "5-6"),
    ("Ova : Nil", "none found", None),
    ("Vitamin D 10.9 ng/mL Deficient", "too low", "10.9"),
]

_REPORT_TYPES = [
    ("cbc_1", "Haemoglobin 13.8 g/dL. Complete blood count", "cbc"),
    ("lipid_1", "Total cholesterol 198 mg/dL. Lipid profile", "lipid"),
    ("metabolic_1", "Metabolic panel. Fasting glucose 96 mg/dL", "metabolic"),
    ("liver_1", "ALT 32 U/L. Liver function test", "liver"),
    ("hba1c_1", "HbA1c 5.6 %", "glucose"),
    ("thyroid_1", "TSH 2.1 mIU/L", "thyroid"),
    ("renal_1", "Renal function test. Creatinine 0.9 mg/dL", "renal"),
    ("urine_1", "Urine protein Negative", "urine"),
    ("stool_1", "Complete stool analysis", "stool"),
    ("dengue_1", "Dengue NS1 antigen Positive", "dengue"),
    ("hormone_1", "Hormone profile", "hormone"),
    ("genetics_1", "Genetic panel", "genetics"),
    ("culture_1", "Culture and sensitivity", "culture"),
]


@pytest.mark.parametrize(("raw", "expected", "number"), _TERM_SETS)
def test_term_set_is_rewritten_without_changing_numbers(
    raw: str,
    expected: str,
    number: str | None,
) -> None:
    result = simplify_module.simplify_text(raw)

    assert expected in result.simplified_text.lower()
    assert result.terms_simplified >= 1
    if number is not None:
        assert number in result.simplified_text


@pytest.mark.parametrize(("name", "raw", "expected_type"), _REPORT_TYPES)
def test_spacy_recognizes_report_types_in_existing_local_fixtures(
    name: str,
    raw: str,
    expected_type: str,
) -> None:
    assert expected_type in simplify_module._matched_report_types(raw), name


@pytest.mark.parametrize(
    "marker",
    [
        "Blood glucose", "HbA1C", "Systolic BP", "Diastolic BP", "LDL", "HDL",
        "Triglycerides", "Haemoglobin", "MCV",
    ],
)
def test_spacy_matches_health_marker_dataset_columns(marker: str) -> None:
    doc = simplify_module._NLP.make_doc(marker)
    matched_terms = {
        simplify_module._NLP.vocab.strings[match_id]
        for match_id, _, _ in simplify_module._TERM_MATCHER(doc)
    }

    assert matched_terms, marker


def test_each_term_is_explained_exactly_once() -> None:
    """A replacement must never be re-matched by a later term.

    Regression: "hemoglobin" expands to text containing "red blood cells",
    which is itself a term. Rescanning produced a double explanation.
    """
    result = simplify_module.simplify_text("Hemoglobin 14.1 g/dL, RBC 4.8")

    assert result.simplified_text.count("carries oxygen") == 1
    assert result.simplified_text.count("carry oxygen") == 1
    assert result.terms_simplified == 3  # hemoglobin, g/dL, RBC


def test_simplifying_twice_is_a_no_op() -> None:
    """Already-simplified text passes through unchanged."""
    first = simplify_module.simplify_text("Hemoglobin 14.1, hematocrit 42, glucose 98.")
    second = simplify_module.simplify_text(first.simplified_text)

    assert second.simplified_text == first.simplified_text
    assert second.terms_simplified == 0


def test_multi_word_term_beats_its_substring() -> None:
    result = simplify_module.simplify_text("White blood cells 7.2")

    assert result.terms_simplified == 1
    assert result.simplified_text == "White blood cells (fight infection) 7.2"


def test_a_term_is_explained_once_per_report() -> None:
    """A lipid panel names cholesterol many times; explain it on first use only."""
    result = simplify_module.simplify_text(
        "Serum Cholesterol 191 mg/dL. HDL-Cholesterol 45 mg/dL. "
        "T.Cholesterol / HDL Cholesterol 4.24"
    )

    assert result.simplified_text.count("(a fat in your blood)") == 1
    assert result.simplified_text.count('(the "good" cholesterol)') == 1
    assert "191" in result.simplified_text
    assert "4.24" in result.simplified_text
    # Running it again changes nothing.
    again = simplify_module.simplify_text(result.simplified_text)
    assert again.simplified_text == result.simplified_text
    assert again.terms_simplified == 0


def test_category_labels_and_names_containing_high_or_low_are_kept() -> None:
    """"High risk" is a category and "high density" is a name, not a flag."""
    result = simplify_module.simplify_text(
        "Over 240 High Risk. Very High. High Density Lipoprotein. Result: High"
    )

    assert "High Risk" in result.simplified_text
    assert "Very High" in result.simplified_text
    assert "High Density Lipoprotein" in result.simplified_text
    assert result.simplified_text.endswith("Result: Higher than normal")
    assert result.terms_simplified == 1


def test_simplify_tml_cbc_report_lists_measured_values() -> None:
    result = simplify_module.simplify_text(
        "CBC FOR DENGUE\n"
        "Hemoglobin (HB) 13.0 - 17.0 g/dl 13.4 15.4 14.0\n"
        "Total RBCs 4.50 - 5.50 10^6luL 4.58 5.08 4.92\n"
        "Platelet Count 150.0 - 450.0 10^9/L 315 237 148\n"
        "WBC Count (TLC) 4.0 - 11.0 x10^9/l 5.5 2.6 2.3\n"
        "UAN # 03-363-444-786 Cell: 0320-8851886"
    )

    assert "Haemoglobin - 13.4" in result.simplified_text
    assert "Total RBC - 4.58" in result.simplified_text
    assert "Platelet Count - 315" in result.simplified_text
    assert "WBC (TLC) - 5.5" in result.simplified_text
    assert "UAN" not in result.simplified_text
    assert "03-363-444-786" not in result.simplified_text


def test_cbc_summary_keeps_differential_rows_past_the_first_ten() -> None:
    result = simplify_module.simplify_text(
        "HAEMATOLOGY REPORT\n"
        "Haemoglobin 10.5 g/dL\nWBC 13.0\nTotal RBC 4.03\n"
        "HCT (PVC) 35.0 %\nMCV 86.8 fL\nMCH 26.8 pg\nMCHC 30.9\n"
        "Platelets 331\nNeutrophils 65 %\nLymphocytes 31 %\n"
        "Monocytes 2 %\nEosinophils 2 %"
    )

    assert "Monocytes - 2" in result.simplified_text
    assert "Eosinophils - 2" in result.simplified_text


def test_simplify_test_catalog_does_not_invent_report_findings() -> None:
    result = simplify_module.simplify_text(
        "TEST LIST\n8 BLOOD SUGAR RANDOM/FASTING 500 1 hours\n"
        "9 BLOOD GROUP 800 1 hours"
    )

    assert "not a patient's results" in result.simplified_text
    assert "not patient results" in result.note
    assert "Blood - 8" not in result.simplified_text
