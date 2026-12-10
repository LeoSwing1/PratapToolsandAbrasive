# Catalogue mapping report — actual client handover

Source archive: `Pratap_Tools_Catalogue_Handover(1).zip`. This report is derived from the supplied consolidated JSON and source-row references. It is not a new extraction of manufacturer PDFs.

- 169 candidate records; 197 source-row references.
- 17 original source files (2 PDFs, 15 photographs) copied byte-for-byte to `private-catalogue/sources/`.
- All candidate records remain references until an Owner records a client selection and approves commercial fields. Zero live product inserts or publication actions were performed.
- Some named brands are inferred in the source notes and still require verification. Unknown manufacturers remain unassigned.

## Brand counts

| Source brand label | Candidates | Handling |
|---|---:|---|
| Makita | 26 | Named source brand; owner confirms exact model and variant. |
| Bosch | 45 | Named source brand; owner confirms exact model and variant. |
| Endico | 22 | ENDICO inactive; confirm brand/model and assortment. |
| UNCONFIRMED-A | 33 | Do not assign; verify manufacturer. |
| UNCONFIRMED-B | 13 | Do not assign; verify manufacturer. |
| UNCONFIRMED-C | 22 | Do not assign; verify manufacturer. |
| UNCONFIRMED-D | 8 | Do not assign; verify manufacturer. |

INGCO is a separate brand navigation record; no candidates were automatically attributed to it. Bosch and Makita labels do not by themselves verify individual inventory.

## Source category distribution and review-only suggestions

| Source category | Candidates | Suggested taxonomy review |
|---|---:|---|
| Drilling and demolition | 56 | Drills OR Hammers / owner selects exact subtype |
| Grinding | 34 | Grinders |
| Cutting | 23 | Cutters OR Saws / owner selects |
| Fastening | 3 | Confirm appropriate category |
| Automotive | 9 | Automotive tools |
| Finishing | 5 | Confirm appropriate category |
| Painting and heat tools | 9 | Painting equipment OR other / owner selects |
| Cleaning | 8 | Cleaning equipment |
| Woodworking | 9 | Woodworking tools |
| Other tools | 4 | Confirm appropriate category |
| Pneumatic | 1 | Confirm appropriate category |
| Welding | 8 | Welding equipment |

## Commercial completeness

| Field | Non-null source values | Approved for sale? |
|---|---:|---|
| Dealer price reference | 12 | No |
| MRP reference | 9 | No |
| GST reference | 12 | No |
| Selling price | 0 | No |
| HSN | 0 | No |
| Stock | 0 | No |
| Packed weight | 0 | No |
| Package dimensions | 0 | No |

## Review flags

- Makita 9553B versus 9553NB; confirm exact model.
- Endico SLOK20 conflicting power/RPM values; AT8 versus CARPER requires review.
- Bosch SH 500 conflicting tool description; GSR12V-31 single/double battery variants kept separate.
- Unconfirmed manufacturer groups A–D must not be guessed.
- ENDICO spare-parts pages 10–11 were not individually transcribed in the handover; obtain precise part numbers.
- No individually approved image mapping. Review/crop original source files manually and upload only exact model images with permission. Manufacturer reference images and price sheets remain private until approved.

## Files and workflow

`private-catalogue/CANDIDATE_MAPPING_REPORT.csv` is a row-wise review mapping with original source references, not a production CSV. It intentionally contains no approved commercial values or automatic classification assignments. `catalogue.json`, `source_rows.csv`, `master_catalogue.csv`, `HANDOVER.md` and all originals are preserved. Owner-only `/admin/catalogue/handover` serves private source downloads; `private-catalogue/` remains gitignored. Never upload the master ZIP itself publicly.

Approved CSV template is unchanged: `sku,name,description,category,hsn,gst_percent,price_inr,stock`. Excel may be converted to CSV after review; retain HSN as text and leading zeros. Maximum 500 items; existing SKU conflicts reject the batch. Direct Excel ingestion is pending.

## 9 December classification revision
Review suggestions now assign the A sheet to Eastman (33), B to Turtle (13), C to Eibenstock (22) using manufacturer model examples; all 68 still require exact model and variant confirmation. The 8 unlabelled welding entries remain UNCONFIRMED-D (Stellar brand itself is client-confirmed, but no exact sheet association proven). Bosch 45, Makita 26, Endico 22 retained; INGCO independent. Existing stable keys, original SKU proposals and original source files retained. `private-catalogue/BRAND_REVIEW_MAPPING.csv` carries detailed review suggestions. No new commercial values or product records.

## 10 December updated handover (supersedes earlier brand counts)
The newly supplied catalogue maps the eight group-D welding candidates to Stellar, in addition to Eastman (33), Turtle (13), Eibenstock (22), Bosch (45), Makita (26), Endico (22). The updated handover itself states that the mapping is based on recorded client clarification, not fresh evidence review. Exact brand/model review remains required for all 76 previously unidentified candidates. All original review keys and proposed SKUs remain unchanged; new catalogue keys are stored as mapped reference aliases. See `docs/catalogue-update/UPDATE_REPORT.md` for the complete current report. Earlier sections are historical records, not the active classification.
