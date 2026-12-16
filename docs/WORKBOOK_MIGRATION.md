# Frozen Planet workbook migration notes

Source: `Frozen Planet GST FP Billing 2026 to 2027.xlsb` (the original XLSB remains outside this repository).

## Worksheets and observed structures

| Worksheet | Purpose | Header row (Excel) |
|---|---|---:|
| Invoice | A4 GST invoice layout | layout/formula sheet |
| Database | Historical Billing/Free transaction lines and appended customer profile columns | 4 |
| SKU | Product master | 3 |
| Controller | FY, invoice controller and print/export settings | controller/layout |
| POS | POS-58 receipt layout | layout sheet |
| Sheet1 | ROI / NE-J&K-Bhutan rates, HSN, EAN | 2 |
| GSTIN | Pivot-style GSTIN report | 6 |
| Sheet3 | Auxiliary sheet | verify manually |
| Sheet2 | POS-58 settings | configuration/layout |

## Reconciled source row counts

- SKU: 139 populated product rows; 131 have a SKU ID; 8 require SKU-code reconciliation.
- Sheet1: 72 regional-rate rows. They are separate pricing records, not duplicate SKU master rows.
- Database: 1,823 transaction rows (20 Billing and 1,803 Free), after excluding the 4-row preamble/header section.
- Customer identity: 35 distinct customer-code/GSTIN pairs were observed in appended profile fields.
- Historical invoice groups observed: 3306, 3406, 3430 and 3510.

## Importer header offsets

The browser importer reads the actual header positions: SKU row index 2 (Excel row 3), Sheet1 index 1 (Excel row 2), Database index 3 (Excel row 4). Data row numbers are retained for review.

## Ambiguities to keep in staging

- Database has both a transaction `Customer` field and a separate appended customer-profile `Customer` field. Keep both; do not auto-merge them.
- Some customer names are `SELECT`/placeholder values and must be reviewed.
- Some free-goods rows have invoice number zero; do not create statutory invoices from these rows automatically.
- SKU rows without SKU IDs need a cross-reference approved by the business.
- Controller and invoice history suggest FY 2026–27 and an invoice controller value of 3510, but the next invoice sequence must be reconciled against the complete register before issue.
- Invoice and POS layouts show different Frozen Planet address strings. Verify registered address independently.
- The source invoice sample shows supplier state code 19 and customer GSTIN state code 21 while displaying CGST/SGST. Validate the actual place of supply before adopting any tax rule.

## Missing source registers

The workbook does not provide a verified full opening stock register or a payment register/verified opening customer receivables. Obtain signed opening balances separately. Never infer missing financial values from invoice formulas or sample rows.
