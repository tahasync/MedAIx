# MedAIx — Semester 1 report draft

**Author:** Adil Hayat Khan

**Status:** Draft for supervisor review, included in v0.2.6

## Chapter 1 — Introduction

### 1.1 Background and problem

Laboratory reports communicate measured results, units and reference intervals to clinicians and patients. A patient reading a scanned report may encounter abbreviations, unfamiliar units and values presented without an explanation of their context. Comparing results across visits can be difficult when reports arrive as separate documents. Everyday activity and wellness information may also be recorded across several tools, making it harder to review a consistent daily picture.

MedAIx addresses these problems through a mobile report-review and wellness workflow. Its purpose is to help users read the information already present in their reports and organize their own observations. It does not diagnose conditions, prescribe treatment or replace a clinician's interpretation. OCR can misread a source document, so users should compare extracted values with the original report.

### 1.2 Aim and objectives

The project aims to make report review and daily wellness tracking easier to navigate while preserving the source measurements. The Semester 1 objectives are to

1. accept report images or PDFs and extract readable English text;
2. present medical terms in plain language using reviewed glossary mappings;
3. display numeric values, units, reference intervals and available historical trends with explanations;
4. support profile completion and daily wellness logging, including recovery from interrupted synchronization;
5. provide optional Android Health Connect import and home-screen actions for common wellness tasks.

### 1.3 Scope

Semester 1 covers Sprints 1–8. Sprints 1–6 deliver the report, profile, trend and wellness flows. Sprint 7 consolidates regression evidence and addresses remaining defects, while Sprint 8 prepares the documentation and defense. Medicine checking and scanning, doctor matching, QR sharing and push notifications remain future roadmap work. The Sprint 7 build gate keeps those later features outside the delivered scope.

The current implementation targets Flutter on Android, backed by FastAPI and a relational database. Neon PostgreSQL is the deployed data store and Render hosts the API. Email and password accounts use Neon Managed Better Auth, and Google sign-in uses Firebase Authentication. Local database configuration follows the API setup guide. Production availability and clinical effectiveness require separate evaluation.

### 1.4 System overview and contributions

The Flutter client organizes screen state through Riverpod providers and repository interfaces. Users select or capture a report, submit it to the API and review the extracted text and plain-language view. The backend uses Tesseract for image OCR and reads selectable PDF text where available. Its report-specific rules and reviewed glossary provide deterministic explanations. SciSpaCy with the `en_core_sci_sm` pipeline supports biomedical text processing in the free-form path; structured reports use deterministic parsing. The system retains numeric values and units from the source rather than generating replacement measurements.

Report views expose available provenance and range comparisons so users can inspect why a result is highlighted. Trends group comparable values over time. Wellness records include manual entries and optional Health Connect imports for steps, sleep and workouts. Android widgets expose daily totals and quick actions, with local queueing for later synchronization. These components connect report review and daily tracking in one application while keeping their data flows distinct.

### 1.5 Team and methodology

The team used Agile Scrum with two-week sprints, daily stand-ups, reviews and retrospectives. Suleman Ahmad facilitated Scrum and led backend and AI/ML work. Muhammad Taha Naeem led Flutter development and user experience. Adil Hayat Khan owned quality assurance, documentation and deployment coordination. The team tracked stories and acceptance criteria in Trello and used advisor feedback to reprioritize the backlog.

### 1.6 Evaluation and limitations

The project uses automated API and Flutter regression tests, visual layout checks and a planned usability exercise. The API documentation records a limited manually transcribed OCR sample and a larger unlabeled image run. The sample results cannot establish accuracy across all report formats. Similarly, passing software tests demonstrates the covered behavior under test conditions and provides no evidence of clinical benefit. Future evaluation should include independent report annotation, clinician review of explanations and representative users completing the intended tasks.

## Chapter 2 — Literature review

### 2.1 Biomedical text simplification

Biomedical text contains specialized terminology and abbreviations whose meanings depend on context. Neumann et al. [1] describe scispaCy models designed for biomedical text processing, including sentence segmentation and other language tasks. The work motivates domain-specific processing but does not establish the accuracy of a downstream patient-facing simplifier.

The UMLS Metathesaurus links names and concepts across biomedical vocabularies [2]. Such resources illustrate how terminology can be normalized and related to explanations. MedAIx uses a project glossary and deterministic rules; it does not claim to implement the full UMLS or a complete terminology linker. A limited glossary is easier to inspect but has narrower coverage. Unrecognized terms and OCR errors still require review against the original.

Generative language models can produce fluent clinical text, yet a scoping review identifies plausible incorrect output and other limitations in medical applications [3]. This motivates preserving measurements separately from explanatory wording. Deterministic templates reduce opportunities for invented values, although they cannot correct an incorrectly extracted value without additional evidence.

A structured laboratory table presents a different problem from free-form prose. A value must remain associated with its analyte, unit and printed interval. A useful evaluation therefore checks each field against the source and records whether an explanation changes the meaning. The deterministic path makes the wording reproducible for a given input, while OCR mistakes and ambiguous layouts remain possible.

### 2.2 Explainability in patient-facing tools

An explanation is useful when a reader can connect a displayed conclusion to its inputs. A systematic review of explainable medical imaging emphasizes human-centered design and evaluation with intended users [4]. Its findings concern imaging systems, so the design principle informs this project without validating the report interface.

MedAIx displays source text, available OCR confidence and the comparison behind a range label. A result can be within or outside the printed interval while still requiring clinical context. The explanation should make that limitation clear. Testing should ask users to identify the source value and explain the comparison in their own words. Confidence in OCR describes extraction evidence and should not be interpreted as certainty about a diagnosis.

### 2.3 Mobile health and personal records

Patient portals provide access to information held by participating providers. A systematic review of adult portals found variation in the functions and outcomes studied and called for clearer classification of features [5]. Mobile personal records can complement provider systems by organizing documents supplied by the user. Their usefulness depends on access, understandable presentation and the effort needed to maintain records.

Health Connect provides a shared Android interface for data such as steps and sleep sessions, subject to user permission [6]. Its metadata can identify the contributing application, although device information may be incomplete [7]. MedAIx uses this context for source labels and combines imported data with manual wellness entries. Home-screen widgets reduce the number of steps needed for frequent actions. Their value should be measured through task completion and user feedback, including cases where data is unavailable or synchronization is delayed.

Offline operation introduces another distinction between recording and synchronization. A locally queued action can be visible before the server receives it. The interface should communicate pending work and allow later reconciliation. Health Connect availability and permission also vary across devices. An evaluation should include interrupted connectivity, denied access and repeated imports alongside a normal sync.

### 2.4 Comparative gap analysis

The comparison below summarizes documented capabilities. Product availability can vary by device, institution and region. It is not a clinical performance ranking.

| System | Plain-language lab explanations | Numeric preservation | Explanation provenance | Offline resilience | Wearable sync |
|---|---|---|---|---|---|
| MyChart [8] | Provider results and trends; simplification not assessed | Displays provider results | Provider-linked context | Not assessed | Not assessed |
| Apple Health [9] | Health records; lab simplification not assessed | Displays supported health records | Participating provider context | Not assessed | Health data on iPhone |
| Health Connect [6] | No report simplification in its exchange role | Exchanges structured health records | Source metadata [7] | App-dependent | Android health and fitness data exchange |
| MedAIx | Deterministic glossary and report explanations | Displays extracted values and units for comparison | Source text and range comparisons | Local queue for supported wellness actions | Optional Health Connect imports |

These entries describe the scope of the cited material and the project implementation. They do not establish the absence of a feature in a competing product. Offline behavior and extraction accuracy require separate testing.

### 2.5 Synthesis

The literature supports combining domain-aware processing with explanations that users can inspect. MedAIx applies this principle through a constrained pipeline and visible source context. Its contribution is the integration of these elements with mobile wellness logging. The next evaluation should measure extraction errors, comprehension and task completion independently so that improvements can be attributed to the relevant component.

## References

1. Neumann, M., King, D., Beltagy, I., & Ammar, W. (2019). *ScispaCy: Fast and Robust Models for Biomedical Natural Language Processing*. BioNLP, 319–327. [DOI](https://aclanthology.org/W19-5034/).
2. U.S. National Library of Medicine. [UMLS Metathesaurus](https://www.nlm.nih.gov/research/umls/knowledge_sources/metathesaurus/index.html).
3. *Assessing the research landscape and clinical utility of large language models: a scoping review* (2024). [BMC Medical Informatics and Decision Making](https://doi.org/10.1186/s12911-024-02459-6).
4. *Explainable medical imaging AI needs human-centered design: guidelines and evidence from a systematic review* (2022). [npj Digital Medicine](https://doi.org/10.1038/s41746-022-00699-2).
5. *Effects of Adult Patient Portals on Patient Empowerment and Health-Related Outcomes: A Systematic Review* (2019). [PubMed](https://pubmed.ncbi.nlm.nih.gov/31438096/).
6. Android Developers. [Health Connect](https://developer.android.com/health-and-fitness/health-connect).
7. Android Developers. [Health Connect data type format](https://developer.android.com/health-and-fitness/health-connect/data-format).
8. Epic. [View medications, test results, bills, and more](https://www.mychart.org/l/en-us/features/view-medications-test-results-bills/).
9. Apple Support. [View health records in Health on iPhone](https://support.apple.com/en-mide/guide/iphone/iph2b3a37ddd/26/ios/26).
