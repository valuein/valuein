# Valuein Data Catalog

> **Last updated**: 2026-12-26  
> **Standardized concepts**: 412  
> **Historical coverage**: fundamentals from 1993 (EDGAR floor) – present

---

## Overview

The Valuein pipeline normalizes 11,900+ raw SEC EDGAR XBRL tags into a set of canonical financial concepts listed below.  Every fact in the dataset carries:

- `standard_concept` — the canonical name from this catalog (or `'Other'` if unmapped)
- `accuracy_score` — standardization confidence (0.0–1.0)

### Accuracy Score Guide

| Score | Meaning | Recommended use |
|-------|---------|----------------|
| 1.00 | Human-verified exact match | Any query |
| 0.70–0.85 | US GAAP taxonomy rule | Any query |
| 0.45–0.65 | Automated pattern match | Use with review |
| 0.30–0.44 | Keyword heuristic | Research / exploratory only |
| 0.00 | Unmapped (`standard_concept = 'Other'`) | Exclude from analytics |

**Recommended filter for production queries:** `accuracy_score >= 0.70`

---

## balance_sheet

### `AccountsPayable`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Trade payables due within a year (IFRS filers - trade and other current payables).

### `AccountsPayableAndAccrued`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Combined accounts payable and accrued liabilities.

### `AccountsReceivable`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Current receivables from customers and others, net of the allowance for credit losses.

### `AccountsReceivableGross`

**Category:** curated  ·  **Flow:** no

Trade accounts receivable before the allowance for doubtful accounts.

### `AccruedCompensation`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Pay, bonuses and benefits owed to employees within a year.

### `AccruedExpenses`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Accrued liabilities due within a year; accrued pay stands in AccruedCompensation where the filer states it apart.

### `AccruedTaxes`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Taxes owed within a year on one line, of every kind the filer puts there (income, payroll, sales, property).  Income taxes alone are TaxPayable.

### `AccumulatedAmortization`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Accumulated amortization on finite-lived intangible assets. IntangibleAssetsNet = IntangibleAssetsGross - this.

### `AccumulatedDepreciation`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Total accumulated depreciation on PP&E.

### `AdditionalPaidInCapital`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Excess of issue price over par value on equity issuances.

### `AFSAmortizedCost`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

Amortized cost basis of available-for-sale securities — the pre-fair-value carrying basis, deliberately separate from AvailableForSaleSecurities (fair value).

### `AllowanceForDoubtfulAccounts`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Reserve against uncollectible receivables.

### `AOCI`

**Unit:** USD  ·  **Category:** comprehensive_income  ·  **Flow:** no

Accumulated other comprehensive income/loss balance.

### `AssetRetirementObligation`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Asset retirement obligation liability (ASC 410) — present value of legally-required asset decommissioning, restoration, or environmental remediation costs.

### `AssetsHeldForSaleCurrent`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Assets held for sale within a year, single assets or a business to be sold or discontinued.

### `AssetsHeldForSaleNoncurrent`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Assets of a business held for sale or discontinued that will be sold after a year.

### `AvailableForSaleSecurities`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

Securities classified as available-for-sale (AFS) under ASC 320
— neither held-to-maturity nor trading.  Carried at fair value
with unrealized gains/losses in OCI.

### `Buildings`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Buildings and improvements at cost (gross PP&E class); Compustat FATB.

### `CapitalizedSoftwareCosts`

**Unit:** USD  ·  **Category:** tech_saas  ·  **Flow:** no

Capitalized internally developed software. Amortized over the
expected useful life (typically 3–5 years).

### `CashAndEquivalents`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** no

Cash, demand deposits, and highly liquid investments with original maturities ≤ 90 days — UNRESTRICTED only (the ASC 210 balance-sheet line). Restricted balances live in RestrictedCash; the ASU 2016-18 cash-flow reconciliation total lives in CashIncludingRestricted.

### `CashIncludingRestricted`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** no

Cash, cash equivalents, AND restricted cash — the ASU 2016-18 cash-flow-statement reconciliation total. Articulates: CashAndEquivalents + RestrictedCash.

### `CommonEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Common shareholders' equity: parent equity less preferred.

### `CommonSharesAuthorized`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** yes

Maximum shares authorized per corporate charter.

### `CommonSharesIssued`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** yes

Total common shares issued (including treasury).

### `CommonSharesOutstanding`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** no

Common shares currently outstanding (issued minus treasury).

### `CommonStockParValue`

**Unit:** USD/share  ·  **Category:** equity  ·  **Flow:** no

Par or stated value per common share.

### `CommonStockValue`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Common stock at par or stated value, as carried in equity (IFRS filers - issued capital).

### `ConstructionInProgress`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Construction in progress at cost (gross PP&E class, not yet depreciated); Compustat FATC.

### `ContractAssets`

**Unit:** USD  ·  **Category:** tech_saas  ·  **Flow:** no

ASC 606 contract assets — earned but unbilled revenue. Common in
multi-year SaaS contracts billed annually but recognized monthly.

### `ConvertibleNotesPayable`

**Category:** curated  ·  **Flow:** no

Notes payable convertible into equity.

### `CurrentAssets`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** no

Total assets expected to be turned into cash or used within a year or one operating cycle.

### `CurrentLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Total obligations due within a year or one operating cycle.

### `CurrentPortionLTD`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** no

Long-term debt maturing within 12 months.

### `DebtCurrent`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Short-term borrowings plus current maturities of long-term debt (us-gaap:DebtCurrent). Replaces ShortTermDebt and CurrentPortionLTD when a gross debt is built from components.

### `DeferredAcquisitionCosts`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** no

Capitalized policy acquisition costs (commissions, underwriting)
amortized over the policy life. Asset on the BS under GAAP.

### `DeferredFinanceCostsNet`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Unamortized debt-issuance costs presented as a contra-liability to
long-term debt (ASU 2015-03).  Material for issuers with frequent
debt refinancings.

### `DeferredRevenueCurrent`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** no

Contract liabilities / deferred revenue (current).

### `DeferredRevenueNoncurrent`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** no

Long-term deferred revenue / contract liabilities.

### `DeferredRevenueTotal`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Total contract liability / deferred revenue (current + noncurrent, ASC 606). Articulates: DeferredRevenueCurrent + DeferredRevenueNoncurrent.

### `DeferredTaxAssetsAfterAllowance`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Total deferred tax assets of the tax note after the valuation allowance and before the deferred tax liabilities are set off.  The balance-sheet line is DeferredTaxAssetsNet.

### `DeferredTaxAssetsCurrent`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Deferred tax assets shown under current assets (before ASU 2015-17).

### `DeferredTaxAssetsGross`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Total deferred tax assets before valuation allowance.  Less
DeferredTaxValuationAllowance it is DeferredTaxAssetsAfterAllowance.

### `DeferredTaxAssetsLiabNet`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Net deferred tax position (DTA − DTL) reported as a single line.
Most filers post-ASU 2015-17 net everything to noncurrent; legacy
current vs. noncurrent split aliases are folded in here.

### `DeferredTaxAssetsNet`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Net deferred tax assets (the long-term line of a classified balance sheet; the current one is DeferredTaxAssetsCurrent).

### `DeferredTaxAssetsNOL`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

DTA from net operating loss carryforwards.

### `DeferredTaxAssetsOther`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Deferred tax assets from sources not separately disclosed.

### `DeferredTaxLiabilities`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Total deferred tax liabilities (gross), before netting against
deferred tax assets.  After netting: DeferredTaxLiabilitiesNet, and
on the balance sheet DeferredTaxLiabNoncurrent.

### `DeferredTaxLiabilitiesCurrent`

**Category:** curated  ·  **Flow:** no

Deferred tax liabilities due within one year.

### `DeferredTaxLiabilitiesNet`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Deferred tax liabilities after the deferred tax assets are set off, as a filing states them under the element of its total.  DeferredTaxLiabNoncurrent is the balance sheet's own line, DeferredTaxAssetsLiabNet the same position with the assets positive.

### `DeferredTaxLiabilitiesOther`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** no

Deferred tax liabilities from sources not separately disclosed.

### `DeferredTaxLiabNoncurrent`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Deferred tax liabilities (non-current).

### `DeferredTaxValuationAllowance`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Valuation allowance against deferred tax assets.

### `Deposits`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Customer deposits (checking, savings, time deposits, money market).
Largest liability on most bank balance sheets and the cheapest
funding source.

### `DepositsInterestBearing`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Interest-bearing customer deposits — component of Deposits.

### `DepositsNoninterestBearing`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Noninterest-bearing customer deposits — component of Deposits.

### `DerivativeAssets`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Derivative assets as presented on the balance sheet, after netting (the gross fair value where the filing states no net amount).

### `DerivativeLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Derivative liabilities as presented on the balance sheet, after netting (the gross fair value where the filing states no net amount).

### `DueToRelatedParties`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Amounts owed to related parties.

### `EquityMethodInvestments`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Equity method investees (20-50% ownership stakes).

### `FederalFundsPurchased`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Overnight borrowings of reserves from other banks.

### `FederalFundsSold`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Overnight loans of excess reserves to other banks.

### `FederalHomeLoanBankAdvances`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Wholesale funding from FHLB system.

### `FinanceLeaseLiabCurrent`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Finance (capital) lease liability due within one year; Compustat DCLO family. Twin of OperatingLeaseLiabCurrent.

### `FinanceLeaseLiabNoncurrent`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Finance (capital) lease liability due after one year; Compustat DCLO family. Twin of OperatingLeaseLiabNoncurrent.

### `FinanceLeaseLiabTotal`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Total finance (capital) lease liability; Compustat DCLO (capitalized lease obligations). Twin of OperatingLeaseLiabTotal.

### `FiniteLivedIntangibles`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Net finite-lived (amortizing) intangible assets — ASC 350 component of IntangibleAssetsNet.

### `Goodwill`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Goodwill from acquisitions, net of impairment.

### `GoodwillAndIntangibles`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Total intangible assets including goodwill, as filed on one line; Compustat INTAN.

### `GoodwillGross`

**Category:** curated  ·  **Flow:** no

Goodwill before accumulated impairment.

### `HeldToMaturitySecurities`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

Held-to-maturity debt securities at amortized cost (banks, insurers); sibling of AvailableForSaleSecurities.

### `IndefiniteLivedIntangibles`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Indefinite-lived intangible assets excluding goodwill (brands, licenses) — ASC 350 component of IntangibleAssetsNet.

### `IntangibleAssetsGross`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Intangible assets at historical cost.

### `IntangibleAssetsNet`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** no

Intangible assets (patents, trademarks, etc.) net of amortization.

### `InterestPayable`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** no

Accrued interest on debt not yet paid.

### `InterestReceivable`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Accrued interest receivable.

### `Inventory`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Inventories held for sale or production, net of write-downs and reserves.

### `InventoryFinishedGoods`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Finished goods inventory (ready for sale).

### `InventoryRawMaterials`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Raw material inventory (unprocessed inputs).

### `InventoryReserve`

**Category:** curated  ·  **Flow:** no

Contra-asset reserve reducing inventory to net realisable value.

### `InventoryWIP`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Work-in-process inventory (partially completed).

### `Investments`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

The investments line of the balance sheet; for an insurer or an asset manager the total of its portfolio.

### `Land`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Land carried at cost (non-depreciating PP&E component).

### `LeaseholdImprovements`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Leasehold improvements at cost (gross PP&E class); Compustat FATL.

### `LiabilitiesHeldForSaleCurrent`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Liabilities of a business held for sale or discontinued, due within a year.

### `LiabilitiesHeldForSaleNoncurrent`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Liabilities of a business held for sale or discontinued, due after a year.

### `LoanLossAllowance`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Reserve held against probable / expected loan losses. CECL under
US GAAP, ECL under IFRS 9. Contra-asset against gross loans.

### `LoansPayableCurrent`

**Category:** curated  ·  **Flow:** no

Loans payable due within one year.

### `LoansReceivable`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Loans and leases held for investment, net of the allowance for credit
losses. Largest asset on most bank balance sheets.

### `LoansReceivableCurrent`

**Unit:** USD  ·  **Category:** receivables  ·  **Flow:** no

Loans, notes and finance receivables due within a year, net of allowance.

### `LoansReceivableNoncurrent`

**Unit:** USD  ·  **Category:** receivables  ·  **Flow:** no

Loans, notes and finance receivables due after a year, net of allowance.

### `LongTermDebt`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt due after 12 months, before unamortized discount or
deferred financing costs.  Excludes lease obligations (use
OperatingLeaseLiabNoncurrent) and current maturities (use
CurrentPortionLTD).

### `LongTermDebtTotal`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt INCLUDING current maturities (the us-gaap:LongTermDebt total). Articulates: LongTermDebt (noncurrent) + CurrentPortionLTD.

### `LongTermInvestments`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

Non-current investment securities.

### `MachineryAndEquipment`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Machinery and equipment at cost (gross PP&E class); Compustat FATE.

### `NoncontrollingInterest`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Outsiders' share of consolidated subsidiaries' permanent equity (minority interest).

### `NoncurrentAssets`

**Category:** curated  ·  **Flow:** no

Total non-current assets.

### `NonperformingLoans`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** no

Loans 90+ days past due or on non-accrual status. NPL ratio
(NPL / total loans) is the canonical asset-quality metric.

### `NotesPayableCurrent`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Short-term notes payable (typically < 12 months).  Distinct from
accounts payable — these are formal promissory notes.

### `NotesReceivableNet`

**Category:** curated  ·  **Flow:** no

Notes receivable, net of allowance.

### `OperatingLeaseLiabCurrent`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Operating lease liability due within a year (IFRS filers - the current lease liability, which IFRS does not split by lease type).

### `OperatingLeaseLiabNoncurrent`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Operating lease liability due after a year (IFRS filers - the noncurrent lease liability, which IFRS does not split by lease type).

### `OperatingLeaseLiabTotal`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** no

Total operating lease liability.

### `OtherAccruedExpenses`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Accrued liabilities due within a year that the filer states as "other", beside its named ones; a part of AccruedExpenses, never the whole.

### `OtherAssets`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Single ``Other Assets`` line item — neither current nor non-current
splits.  Used by issuers that report a flat ``Other Assets`` total.
For the explicitly-current and explicitly-non-current variants use
OtherCurrentAssets / OtherNoncurrentAssets.

### `OtherCurrentAssets`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** no

Current assets not classified elsewhere.

### `OtherCurrentLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Current liabilities not classified elsewhere.

### `OtherEquity`

**Category:** curated  ·  **Flow:** no

Equity components not separately captured by another equity concept.

### `OtherLiabilities`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Single ``Other Liabilities`` line — used by issuers that don't
split current vs non-current.  See OtherCurrentLiabilities /
OtherNoncurrentLiabilities for the split variants.

### `OtherNoncurrentAssets`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** no

Non-current assets not classified elsewhere.

### `OtherNoncurrentLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Non-current liabilities not classified elsewhere.

### `OtherReceivables`

**Category:** curated  ·  **Flow:** no

Receivables other than trade accounts receivable.

### `ParentEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Parent shareholders' equity: common plus preferred, excluding non-controlling interest.

### `PatentsCarryingValue`

**Unit:** USD  ·  **Category:** pharma  ·  **Flow:** no

Net carrying value of acquired or licensed patents.

### `PensionLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Defined benefit pension and postretirement obligations.

### `PensionPlanFundedStatus`

**Unit:** USD  ·  **Category:** pension  ·  **Flow:** no

Pension plan assets minus PBO (funded status).

### `PolicyLiabilities`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** no

Total policy reserves — future obligations to policyholders for
claims, annuities, and policy benefits. Usually the largest
insurance liability.

### `PPEGross`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

PP&E at historical cost before accumulated depreciation.

### `PPENet`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** no

Property, plant and equipment, net of accumulated depreciation and impairment.

### `PreferredEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Preferred stock as filed (carrying value where reported; par-only filings are labelled by the equity bridge). Part of ParentEquity.

### `PreferredLiquidationValue`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Preferred stock liquidation preference. Memo item, in no balance-sheet equation.

### `PreferredSharesAuthorized`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** no

Preferred shares authorized for issuance under the corporate charter.

### `PreferredSharesIssued`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** no

Total preferred shares issued (including any held in treasury).

### `PreferredSharesOutstanding`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** no

Preferred shares currently outstanding (issued minus any held in treasury).

### `PreferredStockParValue`

**Unit:** USD/share  ·  **Category:** equity  ·  **Flow:** no

Par or stated value per preferred share.

### `PrepaidExpenses`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Advance payments for future expenses.

### `ProjectedBenefitObligation`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Pension / OPEB projected benefit obligation.

### `RealEstateAccumulatedDepreciation`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** no

Accumulated depreciation of real estate investment property.

### `RealEstateInvestments`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** no

Net real estate investment property (the REIT PP&E analog).

### `RealEstateInvestmentsGross`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** no

Real estate investment property at cost, before accumulated depreciation.

### `RegulatoryAssetsNoncurrent`

**Unit:** USD  ·  **Category:** utility  ·  **Flow:** no

Costs a regulated utility will recover from customers after a year.

### `RegulatoryLiabilitiesNoncurrent`

**Unit:** USD  ·  **Category:** utility  ·  **Flow:** no

Amounts a regulated utility will return to customers after a year.

### `ReinsuranceRecoverable`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** no

Estimated amounts recoverable from reinsurers for ceded losses.
Important credit exposure to reinsurer counterparties.

### `RestrictedCash`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** no

Cash restricted as to withdrawal or use (collateral, escrow, regulatory deposits). Current and noncurrent variants included; excluded from CashAndEquivalents.

### `RestructuringReserve`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Liability for future restructuring costs (severance, lease exit,
contract termination) accrued under ASC 420 / IAS 37.  Movement
feeds the income statement RestructuringCharges line.

### `RetainedEarnings`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Retained earnings, or the accumulated deficit when negative.

### `RightOfUseAssetFinance`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Finance lease right-of-use asset.

### `RightOfUseAssetOperating`

**Unit:** USD  ·  **Category:** operating  ·  **Flow:** no

Operating lease right-of-use asset (ASC 842).

### `SeparateAccountAssets`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** no

Assets held in separate accounts on behalf of variable annuity /
universal life policyholders. Off-balance-sheet for credit risk
but on-balance-sheet under GAAP/IFRS.

### `ShortTermDebt`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Short-term borrowings, such as commercial paper and bank loans due within a year. Leaves out the current portion of long-term debt.

### `ShortTermInvestments`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** no

Marketable securities and short-term investment holdings.

### `TaxPayable`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** no

Current income taxes owed to tax authorities.  Taxes of every kind on one line are AccruedTaxes.

### `TaxReceivable`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** no

Income taxes receivable (refunds due from tax authorities); Compustat TXR. Twin of TaxPayable.

### `TemporaryEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Mezzanine (temporary) equity total: redeemable equity between liabilities and permanent equity. Never inside TotalEquity.

### `TemporaryNoncontrollingInterest`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Redeemable non-controlling interest (mezzanine). Presented between liabilities and equity, so Assets = Liabilities + Temporary + Total equity only closes with it (Federal Realty FY2018 0000034903-19-000013).

### `TemporaryParentEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Temporary equity attributable to the parent (redeemable preferred plus redeemable common).

### `TemporaryPreferredEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Redeemable (mandatory) preferred stock presented as temporary equity.

### `TotalAssets`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Total assets.

### `TotalCurrentLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Total current liabilities.

### `TotalDebt`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

All interest-bearing debt on the balance sheet: short-term borrowings, commercial paper, the current part of long-term debt and long-term debt; leases only where the filer prints them in a debt line. The filer's own total where it is not below its printed debt lines, else their sum (bridge:TotalDebt names them).

### `TotalEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Permanent equity including non-controlling interest (whole-company book value). Never includes temporary (mezzanine) equity.

### `TotalLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Total liabilities, current and noncurrent, without temporary equity and noncontrolling interests.

### `TotalLiabilitiesAndEquity`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Must equal Total Assets (accounting identity).

### `TotalNoncurrentAssets`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Sum of non-current (long-term) assets.  Reciprocal of CurrentAssets;
together they sum to TotalAssets.  Reported directly by some
issuers (us-gaap:AssetsNoncurrent) and derivable as TotalAssets −
CurrentAssets when not reported.

### `TotalNoncurrentLiabilities`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Total non-current liabilities.

### `TreasuryShares`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** yes

Number of common shares held in treasury.

### `TreasuryStock`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Cost of repurchased shares held in treasury (contra-equity).

### `UnearnedPremiums`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** no

Premiums collected for coverage not yet provided — the deferred
revenue analog for P&C insurers. Earned over the policy period.

### `WarrantyAccrual`

**Unit:** USD  ·  **Category:** balance_sheet_other  ·  **Flow:** no

Product warranty accrual balance (standard + extended warranty obligations).

## cash_flow

### `AccountsPayableChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working capital: accounts payable change.

### `AccountsReceivableChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working capital: accounts receivable change.

### `AccrualsChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working capital: accrued liabilities change.

### `AccruedCompensationChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in employee-related liabilities (accrued compensation and benefits).

### `Acquisitions`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Cash paid for business acquisitions (M&A).

### `BadDebtProvision`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** yes

Credit loss provision (CF add-back).

### `CAPEX`

**Unit:** USD  ·  **Category:** cash_flow_other  ·  **Flow:** yes

Capital expenditure — purchases of property, plant and equipment (us-gaap and IFRS). Falls back to us-gaap:PaymentsToAcquireProductiveAssets (a superset that adds intangibles and other productive assets) only where a filer files no PP&E tag for the period; CONCEPT_PRECEDENCE ranks the PP&E tags first, so a filer that files both (GOOGL) always reports PP&E.

### `CapitalContributions`

**Category:** curated  ·  **Flow:** yes

Cash received as capital contributions from owners.

### `CommonStockIssuance`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Cash proceeds from issuing common stock — IPO, follow-on offering,
private placement.  Distinct from EquityIssuance (broader,
includes non-cash issuances).

### `ContributionsFromNCI`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Cash received from noncontrolling owners of subsidiaries.

### `ConvertibleDebtRepayment`

**Category:** curated  ·  **Flow:** yes

Cash used to repay convertible debt.

### `DebtIssuance`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** yes

Cash received from borrowing (financing activities).

### `DebtIssuanceCosts`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** yes

Fees and costs paid for issuing debt.

### `DebtRepayment`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** yes

Cash paid to repay borrowings (financing activities).

### `DeferredRevenueChange`

**Unit:** USD  ·  **Category:** deferred  ·  **Flow:** yes

Working capital: deferred revenue change.

### `DeferredTaxNonCash`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Non-cash deferred tax provision (CF add-back).

### `DepositsChange`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Change in customer deposits (bank financing cash-flow line).

### `DistributionsToNCI`

**Category:** curated  ·  **Flow:** yes

Cash distributed to non-controlling interests.

### `Divestitures`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Cash received from divesting businesses or subsidiaries.  Mirror of
Acquisitions; together they bracket net M&A activity (the
``net_ma_activity`` field in get_capital_allocation_profile).

### `Dividends`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Cash dividends paid to shareholders.

### `EquityIssuance`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** yes

Cash from issuing common shares (IPO, secondary, option exercises).

### `ExcessTaxBenefitFromSBC`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Tax benefit realised on SBC in excess of grant-date expense.

### `FinanceLeaseRepayment`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Principal repaid on finance (capital) lease obligations, a financing outflow (positive = paid). The ASC 842 tag ranks before the ASC 840 one.

### `FinancingCashFlow`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Net cash provided by or used in financing activities.

### `FinancingCashFlowContinuing`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Financing cash flow from CONTINUING operations only.

### `FinancingCashFlowDiscontinued`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Financing cash flow of discontinued operations; with FinancingCashFlowContinuing it sums to FinancingCashFlow.

### `FXEffectOnCash`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Foreign exchange rate impact on cash balances.

### `GoodwillAcquired`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Goodwill recognized during the period from business combinations.
A direct signal of M&A activity; complements the existing
Acquisitions cash-outflow canonical.

### `IntangiblesPurchase`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Cash spent on intangible assets (patents, software, licenses).

### `InterestPaidCash`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Cash interest paid (supplemental disclosure).

### `InterestPayableChange`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Working capital: interest payable change.

### `InventoryChange`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** yes

Working capital: inventory change.

### `InvestingCashFlow`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Net cash provided by or used in investing activities.

### `InvestingCashFlowContinuing`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Investing cash flow from CONTINUING operations only.

### `InvestingCashFlowDiscontinued`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Investing cash flow of discontinued operations; with InvestingCashFlowContinuing it sums to InvestingCashFlow.

### `InvestmentsPurchase`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** yes

Cash used to purchase investment securities.

### `InvestmentsSale`

**Unit:** USD  ·  **Category:** investments  ·  **Flow:** yes

Proceeds from selling/maturing investment securities.

### `MinorityDistributions`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Dividends/distributions paid to non-controlling interest holders.

### `NetCashFlowDiscontinued`

**Unit:** USD  ·  **Category:** cash_flow_other  ·  **Flow:** yes

The single cash-flow line for discontinued operations, or for cash moved to held-for-sale businesses, that a filer
prints OUTSIDE its operating, investing and financing sections.  It is a term of NetChangeInCash beside the three
section totals and FXEffectOnCash.  Discontinued lines INSIDE a section are OperatingCashFlowDiscontinued and its
siblings.  Read only from the printed statement, where it closes the equation; no raw tag maps here, because
us-gaap:NetCashProvidedByUsedInDiscontinuedOperations is also used for a memo total of in-section lines.

### `NetCashFlowOther`

**Unit:** USD  ·  **Category:** cash_flow_other  ·  **Flow:** yes

The cash-flow line a filer prints OUTSIDE its operating, investing and financing sections that says the change in cash
came from consolidating or deconsolidating funds, variable interest entities or subsidiaries, from cash acquired or
divested with a business, from a reclassification to or from restricted or segregated cash, from restating cash for
inflation (IAS 29, hyperinflationary economies), from the adjustment that conforms a pooled company's fiscal year to
the filer's, or from a predecessor's net cash for a stub month the combined statement adds.  A term of
NetChangeInCash beside the three section totals, FXEffectOnCash and NetCashFlowDiscontinued.  Read only from the
printed statement, where the line closes the equation; no raw tag maps here.

### `NetChangeInCash`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Net change in cash over the period, on the cash basis the filer's cash flow statement uses.

### `OperatingCashFlow`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Net cash provided by or used in operating activities.

### `OperatingCashFlowContinuing`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Operating cash flow from CONTINUING operations only — differs from OperatingCashFlow for filers with discontinued operations.

### `OperatingCashFlowDiscontinued`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Operating cash flow of discontinued operations; with OperatingCashFlowContinuing it sums to OperatingCashFlow.

### `OtherCurrentAssetsChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in other current assets.

### `OtherCurrentLiabilitiesChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in other current liabilities.

### `OtherFinancingCashFlow`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Residual financing cash-flow line the filer labels other (positive = inflow); Compustat FIAO.

### `OtherInvestingPayments`

**Unit:** USD  ·  **Category:** cash_flow_investing  ·  **Flow:** yes

Residual investing cash-flow line the filer labels other, as filed (positive = net cash PAID); Compustat IVACO with the opposite sign.

### `OtherNonCashCharges`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Other non-cash items in net income. The tag is an income (credit), so a charge added back is negative.

### `OtherNoncurrentAssetsChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Change in other noncurrent assets (cash-flow adjustment line).

### `OtherNoncurrentLiabilitiesChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Change in other noncurrent liabilities (cash-flow adjustment line).

### `OtherOperatingAssetsChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in other operating assets (cash-flow adjustment line).

### `OtherOperatingCashFlow`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Residual operating cash-flow line the filer labels other (positive = inflow); Compustat FOPO.

### `OtherOperatingLiabilitiesChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in other operating liabilities (cash-flow adjustment line).

### `PPESale`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** yes

Proceeds from selling PP&E or productive assets.

### `PrepaidExpensesChange`

**Unit:** USD  ·  **Category:** working_capital  ·  **Flow:** yes

Working capital: prepaid expense change.

### `RestrictedCashChange`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

Period change in restricted cash — reconciling item in CF statement.

### `ROUAssetForNewLeases`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** yes

Non-cash: ROU assets obtained for new operating lease liabilities.

### `SBCTaxWithholding`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Tax withholding payments related to equity award settlement.

### `ShareBuyback`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Cash spent repurchasing company shares.

### `ShortTermDebtChange`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Net change in short-term borrowings (maturities of three months or less, positive = net borrowing); Compustat DLCCH.

### `ShortTermDebtIssuance`

**Category:** curated  ·  **Flow:** yes

Cash proceeds from issuing short-term debt.

### `StockBasedCompensation`

**Unit:** USD  ·  **Category:** stock_compensation  ·  **Flow:** yes

Stock-based compensation added back in the cash flow statement, or the expense stated in the notes where the statement has no such line.

### `StockOptionExercise`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Cash received from employees exercising stock options.  Separate
from non-cash equity issuance disclosures.

### `StockPlanProceeds`

**Unit:** USD  ·  **Category:** cash_flow_financing  ·  **Flow:** yes

Cash received for shares issued under employee stock plans, option exercises included.

### `TaxesPaidCash`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Cash income taxes paid (supplemental disclosure).

### `TaxesPayableChange`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Working-capital change in income taxes payable (net of taxes receivable where the filer nets them).

### `UndistributedEquityIncome`

**Unit:** USD  ·  **Category:** cash_flow_operating  ·  **Flow:** yes

Income of affiliates net of the dividends received from them (the cash-flow adjustment); positive when income exceeds dividends.

## supplemental

### `AdjustedFundsFromOperations`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** yes

AFFO = FFO − recurring CapEx − straight-line rent adjustments.
Closer to free-cash-flow-per-share than FFO.

### `CapitalizedInterest`

**Unit:** USD  ·  **Category:** interest  ·  **Flow:** yes

Interest capitalized into the cost of assets during the period (not in interest expense); Compustat INTC.

### `CombinedRatio`

**Unit:** pct  ·  **Category:** insurance  ·  **Flow:** no

Loss ratio + expense ratio. Below 100 % = underwriting profit;
above = underwriting loss. The single most-watched P&C metric.

### `ContingentConsiderationChange`

**Category:** supplemental  ·  **Flow:** no

Fair-value re-measurement of earnout / contingent consideration.

### `DebtMaturityThereafter`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due after year 5.

### `DebtMaturityY1`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due within 12 months.

### `DebtMaturityY2`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due in year 2.

### `DebtMaturityY3`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due in year 3.

### `DebtMaturityY4`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due in year 4.

### `DebtMaturityY5`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Long-term debt principal repayments due in year 5.

### `DefinedContributionCost`

**Category:** expenses  ·  **Flow:** no

401(k) and other defined contribution plan expense.

### `DividendsDeclared`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Cash dividends DECLARED in the period on the common shares, or on all shares where the filer states one amount (the retained-earnings charge); preferred dividends stated apart are PreferredDividendsDeclared. Differs from Dividends (cash PAID, financing cash flow) by dividends-payable timing.

### `FundsFromOperations`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** yes

NAREIT FFO: Net income + Real estate D&A − Gains on property sales.
The standard REIT earnings proxy. AFFO subtracts recurring CapEx
to approximate distributable cash.

### `GrossChargeOffs`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Gross loan charge-offs (CECL allowance-rollforward write-off flow, before recoveries). NET charge-offs (net of recoveries) live in NetChargeOffs.

### `IncrementalDilutiveShares`

**Unit:** shares  ·  **Category:** supplemental  ·  **Flow:** yes

Additional shares from dilutive securities (options, RSUs, convertibles).

### `IntangibleAmortizationThereafter`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles after year 5.

### `IntangibleAmortizationY1`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles in the next 12 months.

### `IntangibleAmortizationY2`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles in year 2.

### `IntangibleAmortizationY3`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles in year 3.

### `IntangibleAmortizationY4`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles in year 4.

### `IntangibleAmortizationY5`

**Unit:** USD  ·  **Category:** intangibles  ·  **Flow:** yes

Expected amortization expense for finite-lived intangibles in year 5.

### `LineOfCreditMax`

**Unit:** USD  ·  **Category:** leverage  ·  **Flow:** no

Maximum (committed) borrowing capacity under all revolving credit
facilities.  Standard credit-strength metric; the drawn portion
sits in ShortTermDebt or LongTermDebt depending on maturity.

### `LossRatio`

**Unit:** pct  ·  **Category:** insurance  ·  **Flow:** no

Claims paid / premiums earned. Sub-100 % means underwriting
profitability before expenses. Industry benchmark for P&C.

### `NetChargeOffs`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Loans written off during the period minus recoveries on previously
charged-off loans. Realized credit losses; flow-side complement to
ProvisionForLoanLosses.

### `NetOperatingIncome`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** yes

Property rental revenue − property operating expenses (excludes
D&A, interest, G&A). Same-store NOI growth is the canonical REIT
operational metric.

### `NumberOfEmployees`

**Category:** operational  ·  **Flow:** no

Total full-time equivalent employees.

### `NumberOfOperatingSegments`

**Category:** segment  ·  **Flow:** no

Number of operating segments, before similar ones are combined into reportable segments.

### `NumberOfSegments`

**Category:** segment  ·  **Flow:** no

Number of reportable segments, the segments the company discloses separately.

### `OccupancyRate`

**Unit:** pct  ·  **Category:** reit  ·  **Flow:** no

Percentage of total rentable square footage currently leased.

### `OilProduction`

**Unit:** barrels  ·  **Category:** energy  ·  **Flow:** yes

Crude oil produced during the period.

### `OperatingLeaseCashPayments`

**Category:** leases  ·  **Flow:** no

Cash paid for operating lease liabilities.

### `OperatingLeaseImputedInterest`

**Category:** non_operating  ·  **Flow:** no

Imputed interest discount on undiscounted lease payments.

### `OperatingLeasePaymentsDue`

**Category:** leases  ·  **Flow:** no

Total undiscounted future operating lease payments.

### `OperatingLeasePaymentsThereafter`

**Category:** leases  ·  **Flow:** no

Operating lease payments due after year 5.

### `OperatingLeasePaymentsY1`

**Category:** leases  ·  **Flow:** no

Operating lease payments due within 12 months.

### `OperatingLeasePaymentsY2`

**Category:** leases  ·  **Flow:** no

Operating lease payments due in year 2.

### `OperatingLeasePaymentsY3`

**Category:** leases  ·  **Flow:** no

Operating lease payments due in year 3.

### `OperatingLeasePaymentsY4`

**Category:** leases  ·  **Flow:** no

Operating lease payments due in year 4.

### `OperatingLeasePaymentsY5`

**Category:** leases  ·  **Flow:** no

Operating lease payments due in year 5.

### `OperatingLeaseWADiscountRate`

**Unit:** pct  ·  **Category:** leases  ·  **Flow:** no

Weighted average discount rate for operating leases.

### `PensionPlanAssets`

**Unit:** USD  ·  **Category:** pension  ·  **Flow:** no

Fair value of defined-benefit plan assets; with ProjectedBenefitObligation it gives the funded status.

### `PreferredDividendsDeclared`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Preferred dividends DECLARED in the period (the equity-statement charge), cash or in kind.

### `ProvedGasReserves`

**Unit:** mcf  ·  **Category:** energy  ·  **Flow:** no

Estimated economically recoverable natural gas reserves.

### `ProvedOilReserves`

**Unit:** barrels  ·  **Category:** energy  ·  **Flow:** no

Estimated quantities of oil that can be economically recovered
under current conditions. Reserve life (reserves / annual
production) is a core upstream operator metric.

### `PublicFloat`

**Unit:** USD  ·  **Category:** equity  ·  **Flow:** no

Aggregate market value of common equity held by non-affiliates as the filer states it on the cover page (dei:EntityPublicFloat), at the last business day of its second fiscal quarter. Filed by the company, not derived from a price.

### `RemainingPerformanceObligation`

**Unit:** USD  ·  **Category:** tech_saas  ·  **Flow:** no

ASC 606 disclosure: total transaction price for unsatisfied
performance obligations. Closest GAAP-disclosed proxy for
contracted backlog / forward revenue (often bigger than ARR for
enterprise SaaS).

### `RevenueDomestic`

**Category:** revenue  ·  **Flow:** no

Revenue from the issuer's home country.

### `RevenueInternational`

**Category:** revenue  ·  **Flow:** no

Revenue from markets outside the issuer's home country.

### `SBCOptionsExercisable`

**Category:** stock_compensation  ·  **Flow:** no

Stock options currently exercisable.

### `SBCOptionsExercisableWAExercisePrice`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted-avg exercise price of options currently exercisable.

### `SBCOptionsExercised`

**Category:** stock_compensation  ·  **Flow:** no

Stock options exercised during the period.

### `SBCOptionsExercisesWAExercisePrice`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted-avg exercise price on options exercised in period.

### `SBCOptionsForfeited`

**Category:** stock_compensation  ·  **Flow:** no

Stock options forfeited during the period.

### `SBCOptionsForfeituresWAExercisePrice`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted-avg exercise price on options forfeited/expired.

### `SBCOptionsGranted`

**Category:** stock_compensation  ·  **Flow:** no

Stock options granted during the period.

### `SBCOptionsGrantsWAExercisePrice`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted-avg exercise price on options granted in period.

### `SBCOptionsGrantsWAGrantDateFairValue`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted-avg grant-date fair value of options granted.

### `SBCOptionsIntrinsicValue`

**Category:** stock_compensation  ·  **Flow:** no

Aggregate intrinsic value of outstanding options.

### `SBCOptionsOutstanding`

**Unit:** shares  ·  **Category:** stock_compensation  ·  **Flow:** no

Stock options currently outstanding.

### `SBCOptionsVestedAndExpectedToVestCount`

**Category:** stock_compensation  ·  **Flow:** no

Number of options vested + expected to vest (outstanding-weighted).

### `SBCOptionsVestedAndExpectedToVestIntrinsicValue`

**Category:** stock_compensation  ·  **Flow:** no

Aggregate intrinsic value of options vested + expected to vest.

### `SBCOptionsVestedAndExpectedToVestWAExercisePrice`

**Category:** stock_compensation  ·  **Flow:** no

Weighted-avg exercise price of options vested + expected to vest.

### `SBCOptionsWAPrice`

**Unit:** USD/share  ·  **Category:** stock_compensation  ·  **Flow:** no

Weighted average exercise price of outstanding options.

### `SBCRSUsGranted`

**Unit:** shares  ·  **Category:** stock_compensation  ·  **Flow:** no

RSUs granted during the period.

### `SBCRSUsNonvestedWAGrantDateFairValue`

**Category:** stock_compensation  ·  **Flow:** no

Weighted-avg grant-date fair value of nonvested RSUs.

### `SBCRSUsOutstanding`

**Category:** stock_compensation  ·  **Flow:** no

Restricted stock units (RSUs) currently outstanding.

### `SBCRSUsVested`

**Unit:** shares  ·  **Category:** stock_compensation  ·  **Flow:** no

RSUs vested during the period.

### `SBCTaxBenefit`

**Category:** tax  ·  **Flow:** no

Income tax benefit from equity compensation.

### `SBCUnrecognizedCost`

**Category:** stock_compensation  ·  **Flow:** no

Remaining unrecognized SBC expense for unvested awards.

### `SegmentRevenue`

**Category:** revenue  ·  **Flow:** no

Revenue / operating profit by reportable segment.

### `ShareRepurchaseAuthorized`

**Category:** shareholder_returns  ·  **Flow:** no

Board-authorized share repurchase program amount.

### `SharesOutstandingCover`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** no

Common shares outstanding as stated on the filing's cover page (dei:EntityCommonStockSharesOutstanding), at the cover's "latest practicable date", not the balance-sheet date.

### `TierOneCapitalRatio`

**Unit:** pct  ·  **Category:** banking  ·  **Flow:** no

Tier 1 capital divided by risk-weighted assets. Basel III
regulatory minimum for well-capitalized banks is 8 %. Below 6 %
triggers prompt corrective action.

### `TotalRiskBasedCapitalRatio`

**Unit:** pct  ·  **Category:** banking  ·  **Flow:** no

Total regulatory capital (Tier 1 + Tier 2) divided by
risk-weighted assets. Basel III minimum is 10.5 % for
well-capitalized banks.

### `TreasurySharesAcquired`

**Unit:** shares  ·  **Category:** equity  ·  **Flow:** yes

Number of shares repurchased into treasury during the period.

### `TreasuryStockAcquired`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Value of treasury stock acquired in the period (equity-statement flow, accrual basis). The cash-settled counterpart is ShareBuyback (financing cash flow).

### `UnrecognizedTaxBenefits`

**Category:** tax  ·  **Flow:** no

Uncertain tax positions that could result in future obligations.

## income

### `AntidilutiveShares`

**Unit:** shares  ·  **Category:** income_other  ·  **Flow:** yes

Shares excluded from diluted EPS as antidilutive.

### `ClaimsAndBenefits`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** yes

Claims paid + change in claim reserves + policyholder benefits.
The largest expense line for most insurers; drives the loss ratio.

### `ClinicalTrialCosts`

**Unit:** USD  ·  **Category:** pharma  ·  **Flow:** yes

Costs incurred running clinical trials. Not always disclosed as a
separate line — often embedded in R&D. When broken out,
reveals development-stage focus.

### `CostOfRevenue`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** yes

Cost of the goods and services sold in the period.

### `CurrentIncomeTaxExpense`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Aggregated current-period income tax expense (federal + state +
foreign).  Distinct from the deferred-tax component, which moves
through DeferredTaxExpense.  Companies that report only an
aggregated figure surface here; per-jurisdiction filers expose
CurrentTaxFederal / CurrentTaxState / CurrentTaxForeign.

### `CurrentTaxFederal`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Federal/national current income tax.

### `CurrentTaxForeign`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Foreign jurisdiction current income tax.

### `CurrentTaxState`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

State and local current income tax.

### `DebtExtinguishmentGainLoss`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Gain (loss) on extinguishment or early retirement of debt — a financing P&L item, deliberately separate from GainLossOnAssetSale (operating asset disposals).

### `DeferredTaxExpense`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Deferred income tax provision from timing differences.

### `DepletionExpense`

**Unit:** USD  ·  **Category:** energy  ·  **Flow:** yes

Period write-down of natural-resource asset basis based on units
extracted. Energy/mining specific cousin of depreciation.

### `DepreciationAndAmortization`

**Unit:** USD  ·  **Category:** fixed_assets  ·  **Flow:** yes

Depreciation, depletion and amortization expense of the period (the total, never one part).

### `DiscontinuedOpsIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Net income from discontinued business segments.

### `DiscontinuedOpsIncomeIncludingNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Income from discontinued operations, net of tax, including the NCI portion (the un-suffixed FASB NetOfTax tag is the consolidated total — same triplet pattern as ProfitLoss). Parent-only scope: DiscontinuedOpsIncome.

### `DividendPerShare`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Dividend per common share, declared or paid as the filer states it.

### `EffectiveTaxRate`

**Unit:** pct  ·  **Category:** tax  ·  **Flow:** yes

Effective income tax rate.

### `EPSBasic`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Basic earnings per share.

### `EPSBasicAndDiluted`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Combined basic and diluted EPS (equal when no dilutive securities).

### `EPSContinuingOpsBasic`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Basic EPS from continuing operations.

### `EPSContinuingOpsDiluted`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Diluted EPS from continuing operations.

### `EPSDiluted`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Diluted earnings per share, counting options, awards and convertibles that would lower it.

### `EPSDiscontinuedOpsBasic`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Basic EPS from discontinued operations.

### `EPSDiscontinuedOpsDiluted`

**Unit:** USD/share  ·  **Category:** per_share  ·  **Flow:** yes

Diluted EPS from discontinued operations.

### `EquityMethodIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Share of income from unconsolidated affiliates (20-50% ownership).

### `ExplorationCosts`

**Unit:** USD  ·  **Category:** energy  ·  **Flow:** yes

Cost of exploring for new oil/gas/mineral reserves. Often
written off in the period (successful efforts vs full cost
accounting choice matters here).

### `ExplorationExpense`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Exploration costs for extractive industries (oil/gas, mining).

### `FeesAndCommissions`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Fee income from deposit accounts, cards, advisory, custody.

### `ForeignCurrencyGainLoss`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

FX translation and transaction gains/losses.

### `GainLossOnAssetSale`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Gains/losses on asset dispositions and debt extinguishments.

### `GainLossOnInvestments`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Realized and unrealized gains/losses on investment securities.

### `GeneralAndAdmin`

**Unit:** USD  ·  **Category:** income_other  ·  **Flow:** yes

G&A — corporate overhead, management, office costs.

### `GrossProfit`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Revenue less the cost of revenue.

### `ImpairmentCharges`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Asset write-downs to fair value (goodwill, intangibles, PP&E).

### `IncomeContinuingOps`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Net income from continuing operations.

### `IncomeContinuingOpsIncludingNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Income from continuing operations including the portion attributable to noncontrolling interests (consolidated scope). Parent-only scope: IncomeContinuingOps.

### `IncomeTaxExpense`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Income tax expense or benefit on continuing operations, current plus deferred.

### `InProcessRD`

**Unit:** USD  ·  **Category:** pharma  ·  **Flow:** yes

In-process research & development acquired in M&A. Charged off
at acquisition under US GAAP if abandoned; otherwise capitalized.

### `InsuranceCommissions`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** yes

Commission income for insurance agencies and brokerages.

### `InsurancePremiums`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** yes

Premiums earned during the period. The core revenue line for any
insurance carrier; net of premiums ceded to reinsurers.

### `IntangibleAmortization`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Amortization of intangible assets for the period.

### `InterestExpense`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Cost of debt financing.  Bloomberg: IS_INT_EXPENSE.

### `InterestExpenseBank`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Interest paid on deposits, borrowings, FHLB advances. Bank-specific.

### `InterestExpenseNet`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Interest income and expense in one net line. The tag is an income (credit), so a net expense is negative.

### `InterestIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Interest and dividend income from investments.

### `InterestIncomeBank`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Interest earned on loans and investment securities. Bank-specific.

### `InterestIncomeLoans`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Interest and fees earned on loans and leases, the largest part of a bank's interest income (InterestIncomeBank is the whole).

### `LaborExpense`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Wages, salaries and related employee costs stated as one line.

### `LegalFees`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Costs of lawyers, litigation, arbitration and settlements the filer states apart; a part of ProfessionalFees where it states both.

### `LitigationSettlementExpense`

**Category:** curated  ·  **Flow:** yes

Expense recognised for litigation settlements.

### `MilestonePaymentsRevenue`

**Unit:** USD  ·  **Category:** pharma  ·  **Flow:** yes

Upfront / milestone / royalty payments under licensing or
collaboration agreements (often with big-pharma partners).

### `NetIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Bottom-line profit attributable to the parent.  Strict prevents OCI and per-share variants.

### `NetIncomeIncludingNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Consolidated net income including non-controlling interest — institutional total. Additive to parent-only NetIncome.

### `NetIncomeNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Net income or loss attributable to noncontrolling interests.

### `NetIncomeToCommon`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Net income available to common shareholders, after preferred dividends (IFRS filers - profit attributable to the owners of the parent).

### `NetIncomeToCommonDiluted`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Net income available to common stockholders on the DILUTED basis (the diluted EPS numerator, after dilutive adjustments). The basic-basis figure lives in NetIncomeToCommon, which the eps_01 identity multiplies by EPSBasic.

### `NetInterestIncome`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Total interest income on loans and investments minus interest
expense on deposits and borrowings. Bank equivalent of gross
profit — the core of bank profitability.

### `NetInterestIncomeAfterProvision`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Net interest income AFTER provision for credit losses — the post-provision bank P&L subtotal. Pre-provision NII lives in NetInterestIncome.

### `NetInvestmentIncome`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** yes

Income from investments after investment expense, before realized gains; a revenue line of insurers.

### `NetPeriodicBenefitCost`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Pension / OPEB net periodic benefit cost (per ASC 715).

### `NonInterestExpense`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Operating expenses unrelated to interest cost (compensation,
occupancy, technology, regulatory). Drives the bank efficiency
ratio (NonInterestExpense / (NetInterestIncome + NonInterestIncome)).

### `NonInterestIncome`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Fee income, trading revenue, advisory, brokerage commissions
— bank revenue that does not derive from net interest spread.

### `OperatingExpenses`

**Unit:** USD  ·  **Category:** operating  ·  **Flow:** yes

Total operating expenses (SGA + R&D + D&A + other operating).

### `OperatingIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Income from operations, before interest, other nonoperating items and income taxes.

### `OtherIncome`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

Single ``Other Income'' line — issuer-disclosed bucket for
non-operating income items not otherwise classified.  Use
OtherNonOperating for the netted version.

### `OtherInterestIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Interest a filer states as "other", beside its main interest lines (a bank's other earning assets, sundry interest); a part of the interest income, never the whole.

### `OtherNonOperating`

**Unit:** USD  ·  **Category:** operating  ·  **Flow:** yes

Miscellaneous non-operating income/expense.

### `OtherOperatingExpense`

**Unit:** USD  ·  **Category:** operating  ·  **Flow:** yes

Miscellaneous operating expenses not classified elsewhere.

### `OtherRevenue`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** yes

Revenue not classified in primary categories.

### `PolicyAcquisitionCosts`

**Unit:** USD  ·  **Category:** insurance  ·  **Flow:** yes

Cost of writing new policies (commissions, underwriting). May be
capitalized as Deferred Acquisition Costs and amortized.

### `PreferredDividends`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

Preferred dividends deducted from net income to reach income available to common shareholders; Compustat DVP.

### `PreferredDividendsAndAdjustments`

**Unit:** USD  ·  **Category:** shareholder_returns  ·  **Flow:** yes

The whole bridge from net income to income available to common shareholders - preferred dividends plus deemed dividends, redemption premiums and accretion.

### `PretaxIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Earnings before income taxes (EBT).  Bloomberg: IS_INC_BEF_TAX.

### `PretaxIncomeDomestic`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Pretax income from continuing operations attributable to DOMESTIC operations (ASC 740 disclosure component of PretaxIncome).

### `PretaxIncomeForeign`

**Unit:** USD  ·  **Category:** tax  ·  **Flow:** yes

Pretax income from continuing operations attributable to FOREIGN operations (ASC 740 disclosure component of PretaxIncome).

### `ProductRevenue`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** yes

Revenue from sale of goods/products (pre-ASC-606 SalesRevenueGoodsNet line). Component of TotalRevenue; pairs with ServiceRevenue.

### `ProfessionalFees`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Legal, audit, consulting, and professional service costs.  Legal costs alone are LegalFees.

### `ProvisionForLoanLosses`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Charge to income for expected loan losses (CECL under US GAAP /
ECL under IFRS 9). Negative impact on earnings; movement in
LoanLossAllowance.

### `RelatedPartyRevenue`

**Category:** curated  ·  **Flow:** yes

Revenue earned from related parties.

### `RentalRevenue`

**Unit:** USD  ·  **Category:** reit  ·  **Flow:** yes

Lessor rental / lease income (ASC 842 lessor and legacy operating-lease revenue lines). The REIT top line; component of TotalRevenue.

### `RentAndOccupancy`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Lease, rent, and occupancy expense.

### `ResearchAndDevelopment`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

R&D expense — forward-looking innovation investment indicator.

### `RestructuringCharges`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

One-time reorganization, layoff, and facility closure costs.

### `SBCDilutiveAdjustment`

**Unit:** shares  ·  **Category:** per_share  ·  **Flow:** yes

Adjustment to weighted-average diluted shares for option / RSU /
warrant dilution.  Equals WeightedAvgSharesDiluted minus
WeightedAvgSharesBasic.

### `SellingAndMarketing`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Sales, marketing, and advertising costs.

### `SellingGeneralAdmin`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

SG&A — combined selling, general and administrative overhead.

### `ServiceRevenue`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** yes

Revenue from services (pre-ASC-606 SalesRevenueServicesNet line). Component of TotalRevenue; pairs with ProductRevenue.

### `ShortTermLeaseCost`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** yes

Short-term lease cost (ASC 842 component — leases ≤ 12 months, off-balance-sheet). Component of TotalLeaseCost.

### `StatutoryTaxRate`

**Unit:** pct  ·  **Category:** tax  ·  **Flow:** no

Statutory federal income tax rate from the rate-reconciliation footnote (21% post-TCJA, 35% pre-2018). Distinct from the realized EffectiveTaxRate.

### `SubscriptionRevenue`

**Unit:** USD  ·  **Category:** tech_saas  ·  **Flow:** yes

Recurring revenue from SaaS subscriptions. Not a standardized
XBRL tag — companies disclose under various extensions; mostly
reachable through the cost-of-revenue product/service split.

### `TotalCostsAndExpenses`

**Unit:** USD  ·  **Category:** expenses  ·  **Flow:** yes

Total costs and expenses as the income statement prints them, before non-operating items. An insurer's total of benefits, losses and expenses holds all of its costs, interest included.

### `TotalLeaseCost`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** yes

Total ASC 842 lease cost: operating lease cost + finance-lease amortization and interest + variable + short-term. Broader than RentAndOccupancy (rent economics only).

### `TotalRevenue`

**Unit:** USD  ·  **Category:** revenue  ·  **Flow:** yes

Total revenue as the filing's income statement prints it, the last total above the first cost line, or the only revenue line of a statement that prints no total. Where the statement deducts excise tax, allowances or a provision for bad debts and prints a net revenue line above the costs, that net line is the revenue. Never a segment, a product line or a figure of a note.

### `TradingRevenue`

**Unit:** USD  ·  **Category:** banking  ·  **Flow:** yes

Realized + unrealized gains/losses from trading book activity.

### `VariableLeaseCost`

**Unit:** USD  ·  **Category:** leases  ·  **Flow:** yes

Variable lease cost (ASC 842 component — usage/index-linked payments not in the lease liability). Component of TotalLeaseCost.

### `WeightedAvgSharesBasic`

**Unit:** shares  ·  **Category:** income_other  ·  **Flow:** yes

Weighted average basic shares outstanding.

### `WeightedAvgSharesDiluted`

**Unit:** shares  ·  **Category:** income_other  ·  **Flow:** yes

Weighted average diluted shares outstanding.

## comprehensive_income

### `AociOtherChange`

**Unit:** USD  ·  **Category:** comprehensive_income  ·  **Flow:** yes

A change of the accumulated-OCI balance in the year that is not other comprehensive income, read from the row the equity statement prints in the accumulated-OCI column (the cumulative effect of a new accounting standard, the purchase of a noncontrolling interest). A term of the AOCI roll-forward and of the comprehensive-income walk, stored at its filed value; never a difference computed to close a check.

### `ComprehensiveIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Comprehensive income attributable to the PARENT (net income + OCI). Pairs with NetIncome + OtherComprehensiveIncome, which are both parent-scope.

### `ComprehensiveIncomeIncludingNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

CONSOLIDATED comprehensive income including non-controlling interest. Pairs with NetIncomeIncludingNCI + OtherComprehensiveIncomeIncludingNCI.

### `ComprehensiveIncomeNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Comprehensive income attributable to non-controlling interests.

### `InvesteeComprehensiveIncome`

**Unit:** USD  ·  **Category:** comprehensive_income  ·  **Flow:** yes

The company's share of an equity-method investee's comprehensive income, a line some filers print between the total OCI and their comprehensive income. A term of the parent's comprehensive-income walk at its printed value; written only where the statement prints it.

### `OCICashFlowHedges`

**Unit:** USD  ·  **Category:** liquidity  ·  **Flow:** yes

OCI — cash flow hedge gains/losses of the period after reclassification and tax.

### `OCIForeignCurrency`

**Unit:** USD  ·  **Category:** non_operating  ·  **Flow:** yes

OCI — foreign currency translation adjustments.

### `OCIPensions`

**Unit:** USD  ·  **Category:** pension  ·  **Flow:** yes

OCI — pension and postretirement benefit plan adjustments. The tags are debits, so a loss is positive.

### `OCISecurities`

**Unit:** USD  ·  **Category:** comprehensive_income  ·  **Flow:** yes

OCI — unrealized gains/losses on available-for-sale securities.

### `OtherComprehensiveIncome`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

Total OCI net of tax attributable to the PARENT. Parent-scope so it pairs with NetIncome, matching the analyst default set by the NetIncome / NetIncomeIncludingNCI split.

### `OtherComprehensiveIncomeIncludingNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

CONSOLIDATED total OCI net of tax, including the portion attributable to non-controlling interest.

### `OtherComprehensiveIncomeNCI`

**Unit:** USD  ·  **Category:** profitability  ·  **Flow:** yes

OCI attributable to non-controlling interests. Exists to CLAIM this tag; with no rule of its own it fell through the starts-with tier into the OtherComprehensiveIncome TOTAL, booking a component as a consolidated total.

### `ReclassificationFromAOCI`

**Unit:** USD  ·  **Category:** comprehensive_income  ·  **Flow:** yes

Amounts reclassified out of AOCI into net income this period.

---

## Financial Ratios

The pipeline also derives **169 financial ratios** per company into the `ratio` table (exported as `ratio.parquet`), spanning profitability, per-share, liquidity, efficiency, leverage, forensic, growth/CAGR, and sector-percentile ranks.

### Annual (FY) vs Trailing-Twelve-Month (TTM)

The `ratio` table holds BOTH annual (`fiscal_period = 'FY'`, `is_ttm = false`) and trailing-twelve-month (`fiscal_period = 'TTM'`, `is_ttm = true`) rows per company. TTM is the sum/normalization of the latest four reported quarters, dated at the entity's most recent quarter close, so it is the most-current read; FY rows are dated at fiscal-year close. TTM rows exist ONLY for the profitability, per_share, liquidity, efficiency, leverage, and valuation categories, for `altman_z_prime`, `altman_z_double_prime` and `sloan_accruals`, and for the sector-percentile ranks of those ratios; everything else is annual-only. A ratio over an average balance uses the average of the opening and closing balance on annual rows, and the closing balance on trailing rows and in a company's first year. Money and per-share ratios are in the currency the company reports in (`ratio.currency`). Always filter on a single period (e.g. `WHERE is_ttm = FALSE`, or `WHERE fiscal_period = 'FY'`); a raw `read_table('ratio')` query that does NOT filter `is_ttm` / `fiscal_period` returns FY + TTM rows for the same metric and DOUBLE-COUNTS companies in a screen. The SDK SQL templates already filter by a single fiscal_period, so they are safe — this warning is for raw DuckDB queries.

Each `ratio` row carries: `entity_id`, `ratio_name`, `category`, `value`, `unit`, `period_end`, `fiscal_year`, `fiscal_period` (`'FY'` | `'TTM'`), `is_ttm` (bool), `confidence_score`, `accepted_at`, `computed_at`, `ingested_at`. Of the 169 ratios, 103 are materialized for both FY and TTM; the remaining 66 are annual-only. `ratio` is append-on-restatement: `accepted_at` is the PIT vintage (max(accepted_at) of the input facts). Filter `accepted_at <= as_of` then take the latest vintage to avoid look-ahead bias, mirroring `fact.accepted_at`; a `*_sector_pctile` rank row carries the time of the ratio it ranks.

### Profitability

*35 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `gross_profit_margin` | ratio | yes | Gross profit divided by revenue. |
| `operating_margin` | ratio | yes | Operating income divided by revenue. |
| `net_margin` | ratio | yes | Net income divided by revenue. |
| `pretax_income_margin` | ratio | yes | Pre-tax income divided by revenue. |
| `cost_of_revenue_margin` | ratio | yes | Cost of revenue divided by revenue. |
| `opex_margin` | ratio | yes | Operating expenses as the income statement totals them, divided by revenue. A company that states no cost of sales, such as a utility or an online travel agency, has all its operating costs in that total. |
| `da_margin` | ratio | yes | Depreciation & amortization divided by revenue. |
| `interest_expense_margin` | ratio | yes | Interest expense divided by revenue. |
| `net_interest_income_to_revenue` | ratio | yes | Net interest income divided by revenue. |
| `net_interest_margin` | ratio | yes | Bank years only: net interest income divided by average total assets (the spread). |
| `sga_margin` | ratio | yes | Selling, general & administrative expense divided by revenue. |
| `total_expense_margin` | ratio | yes | All costs and expenses as the income statement totals them, cost of sales included, divided by revenue; revenue less operating income where no total is filed. |
| `rd_margin` | ratio | yes | Research & development expense divided by revenue. |
| `ocf_margin` | ratio | yes | Operating cash flow divided by revenue. |
| `fcf_margin` | ratio | yes | Free cash flow divided by revenue. |
| `roic` | ratio | yes | Return on invested capital — NOPAT divided by invested capital. |
| `invested_capital` | USD | yes | Total assets less cash, short-term investments and non-interest-bearing current liabilities. |
| `nopat` | USD | yes | Net operating profit after tax. |
| `return_on_assets` | ratio | yes | Net income divided by average total assets. |
| `return_on_equity` | ratio | yes | Net income to common shareholders divided by average common shareholders' equity. |
| `return_on_parent_equity` | ratio | yes | Net income divided by average shareholders' equity, preferred stock included. |
| `return_on_total_equity` | ratio | yes | Net income including noncontrolling interests divided by average total equity. |
| `ebitda` | USD | yes | Earnings before interest, taxes, depreciation & amortization. |
| `ebitda_margin` | ratio | yes | EBITDA divided by revenue. |
| `roce` | ratio | yes | Return on capital employed — EBIT divided by capital employed. |
| `roce_nopat` | ratio | yes | Return on capital employed computed on NOPAT instead of EBIT. |
| `return_on_tangible_equity` | ratio | yes | Net income to common shareholders divided by year-end common equity less goodwill and intangible assets. |
| `effective_tax_rate` | ratio | yes | Income-tax expense divided by pre-tax income. |
| `tax_burden` | ratio | yes | DuPont tax burden — net income divided by pre-tax income. |
| `interest_burden` | ratio | yes | DuPont interest burden — pre-tax income divided by EBIT. |
| `fcf_conversion` | ratio | yes | Free cash flow divided by net income. |
| `fcf_to_ebitda` | ratio | yes | Free cash flow divided by EBITDA. |
| `payout_ratio` | ratio | yes | Dividends paid divided by net income. |
| `retention_ratio` | ratio | yes | One minus the payout ratio (earnings retained). |
| `sustainable_growth_rate` | ratio | yes | ROE multiplied by the retention ratio — internally fundable growth. |

### Per Share

*11 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `book_value_per_share` | USD/share | yes | Common shareholders' equity divided by common shares outstanding at the balance date. |
| `retained_earnings_per_share` | USD/share | yes | Retained earnings divided by diluted shares. |
| `owner_earnings_per_share` | USD/share | yes | Owner earnings (Buffett definition) divided by diluted shares. |
| `fcf_per_share` | USD/share | yes | Free cash flow divided by diluted shares. |
| `dividends_per_share` | USD/share | yes | Cash dividends paid to common shareholders divided by diluted shares. |
| `sales_per_share` | USD/share | yes | Revenue divided by diluted shares. |
| `cash_per_share` | USD/share | yes | Cash, cash equivalents and short-term investments divided by diluted shares. |
| `ebitda_per_share` | USD/share | yes | EBITDA divided by diluted shares. |
| `tangible_book_value_per_share` | USD/share | yes | Common equity less goodwill and intangible assets, divided by common shares outstanding at the balance date. |
| `eps_basic` | USD/share | yes | Basic earnings per share. |
| `eps_diluted` | USD/share | yes | Diluted earnings per share. |

### Liquidity

*5 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `current_ratio` | ratio | yes | Current assets divided by current liabilities. |
| `quick_ratio` | ratio | yes | Current assets excluding inventory divided by current liabilities. |
| `cash_ratio` | ratio | yes | Cash & equivalents divided by current liabilities. |
| `working_capital` | USD | yes | Current assets minus current liabilities. |
| `net_working_capital` | USD | yes | Current assets less cash, minus current liabilities less all debt due within a year. |

### Efficiency

*15 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `days_sales_outstanding` | days | yes | Average collection period on receivables, on the closing balance. |
| `days_inventory_outstanding` | days | yes | Average days inventory is held before sale, on the closing balance. |
| `days_payable_outstanding` | days | yes | Average days taken to pay suppliers, on the closing balance. |
| `cash_conversion_cycle` | days | yes | DSO + DIO − DPO — days to convert investments into cash. |
| `cash_to_earnings` | ratio | yes | Operating cash flow divided by net income. |
| `capex_to_depreciation` | ratio | yes | Capital expenditure divided by depreciation and amortization. |
| `capex_to_revenue` | ratio | yes | Capital expenditure divided by revenue. |
| `asset_turnover` | ratio | yes | Revenue divided by average total assets. |
| `equity_multiplier` | ratio | yes | DuPont leverage — average assets divided by average equity. |
| `defensive_interval_ratio` | days | yes | Days of cost of revenue, SG&A and R&D covered by cash, short-term investments and receivables. |
| `fixed_asset_turnover` | ratio | yes | Revenue divided by average net fixed assets. |
| `inventory_turnover` | ratio | yes | Cost of revenue divided by average inventory. |
| `receivables_turnover` | ratio | yes | Revenue divided by average receivables. |
| `payables_turnover` | ratio | yes | Cost of revenue divided by average payables. |
| `working_capital_turnover` | ratio | yes | Revenue divided by average working capital. |

### Leverage

*14 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `gross_debt` | USD | yes | Total interest-bearing debt (short + long term). |
| `net_debt` | USD | yes | Gross debt minus cash, cash equivalents and short-term investments. |
| `net_debt_to_ebitda` | ratio | yes | Net debt (gross debt minus cash, cash equivalents and short-term investments) divided by EBITDA. |
| `liabilities_to_assets` | ratio | yes | Total liabilities divided by total assets. |
| `debt_to_assets` | ratio | yes | Gross debt divided by total assets. |
| `debt_to_equity` | ratio | yes | Gross debt divided by total equity, noncontrolling interests included. |
| `liabilities_to_equity` | ratio | yes | Total liabilities divided by total equity, noncontrolling interests included. |
| `long_term_debt_to_equity` | ratio | yes | Long-term debt divided by total equity, noncontrolling interests included. |
| `interest_coverage` | ratio | yes | EBIT divided by interest expense. |
| `debt_to_capital` | ratio | yes | Gross debt divided by total capital (debt + equity). |
| `long_term_debt_to_capital` | ratio | yes | Long-term debt divided by total capital (all debt + equity). |
| `ebitda_interest_coverage` | ratio | yes | EBITDA divided by interest expense. |
| `cash_flow_to_debt` | ratio | yes | Operating cash flow divided by gross debt. |
| `dividend_coverage` | ratio | yes | Net income divided by dividends paid. |

### Reference values without a share price

*2 ratios · TTM available*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `graham_number` | USD/share | yes | Graham number: square root of 22.5 x diluted EPS x book value per share. |
| `ncav_per_share` | USD/share | yes | Net current asset value per share: current assets less all liabilities and preferred stock, divided by diluted shares. |

### Forensic

*5 ratios · TTM for 3 of them*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `piotroski_f_score` | score | no | Piotroski F-Score (0–9) — fundamental strength. |
| `altman_z_prime` | score | yes | Altman Z'-Score for private/non-listed manufacturers. |
| `altman_z_double_prime` | score | yes | Altman Z''-Score for non-manufacturers / emerging markets. |
| `beneish_m_score` | score | no | Beneish M-Score: above -1.78 the accounts resemble those of known manipulators; a score, not a probability. |
| `sloan_accruals` | ratio | yes | Sloan accrual ratio — accrual vs cash earnings quality. |

### Growth / CAGR

*60 ratios · annual-only (no TTM)*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `revenue_cagr_1y` | ratio | no | Year-over-year growth in revenue (the 1-year CAGR variant). |
| `revenue_cagr_3y` | ratio | no | 3-year compound annual growth rate of revenue. |
| `revenue_cagr_5y` | ratio | no | 5-year compound annual growth rate of revenue. |
| `revenue_cagr_7y` | ratio | no | 7-year compound annual growth rate of revenue. |
| `revenue_cagr_10y` | ratio | no | 10-year compound annual growth rate of revenue. |
| `net_income_cagr_1y` | ratio | no | Year-over-year growth in net income (the 1-year CAGR variant). |
| `net_income_cagr_3y` | ratio | no | 3-year compound annual growth rate of net income. |
| `net_income_cagr_5y` | ratio | no | 5-year compound annual growth rate of net income. |
| `net_income_cagr_7y` | ratio | no | 7-year compound annual growth rate of net income. |
| `net_income_cagr_10y` | ratio | no | 10-year compound annual growth rate of net income. |
| `gross_profit_cagr_1y` | ratio | no | Year-over-year growth in gross profit (the 1-year CAGR variant). |
| `gross_profit_cagr_3y` | ratio | no | 3-year compound annual growth rate of gross profit. |
| `gross_profit_cagr_5y` | ratio | no | 5-year compound annual growth rate of gross profit. |
| `gross_profit_cagr_7y` | ratio | no | 7-year compound annual growth rate of gross profit. |
| `gross_profit_cagr_10y` | ratio | no | 10-year compound annual growth rate of gross profit. |
| `operating_income_cagr_1y` | ratio | no | Year-over-year growth in operating income (the 1-year CAGR variant). |
| `operating_income_cagr_3y` | ratio | no | 3-year compound annual growth rate of operating income. |
| `operating_income_cagr_5y` | ratio | no | 5-year compound annual growth rate of operating income. |
| `operating_income_cagr_7y` | ratio | no | 7-year compound annual growth rate of operating income. |
| `operating_income_cagr_10y` | ratio | no | 10-year compound annual growth rate of operating income. |
| `ebitda_cagr_1y` | ratio | no | Year-over-year growth in EBITDA (the 1-year CAGR variant). |
| `ebitda_cagr_3y` | ratio | no | 3-year compound annual growth rate of EBITDA. |
| `ebitda_cagr_5y` | ratio | no | 5-year compound annual growth rate of EBITDA. |
| `ebitda_cagr_7y` | ratio | no | 7-year compound annual growth rate of EBITDA. |
| `ebitda_cagr_10y` | ratio | no | 10-year compound annual growth rate of EBITDA. |
| `eps_cagr_1y` | ratio | no | Year-over-year growth in diluted EPS (the 1-year CAGR variant). |
| `eps_cagr_3y` | ratio | no | 3-year compound annual growth rate of diluted EPS. |
| `eps_cagr_5y` | ratio | no | 5-year compound annual growth rate of diluted EPS. |
| `eps_cagr_7y` | ratio | no | 7-year compound annual growth rate of diluted EPS. |
| `eps_cagr_10y` | ratio | no | 10-year compound annual growth rate of diluted EPS. |
| `total_assets_cagr_1y` | ratio | no | Year-over-year growth in total assets (the 1-year CAGR variant). |
| `total_assets_cagr_3y` | ratio | no | 3-year compound annual growth rate of total assets. |
| `total_assets_cagr_5y` | ratio | no | 5-year compound annual growth rate of total assets. |
| `total_assets_cagr_7y` | ratio | no | 7-year compound annual growth rate of total assets. |
| `total_assets_cagr_10y` | ratio | no | 10-year compound annual growth rate of total assets. |
| `common_equity_cagr_1y` | ratio | no | Year-over-year growth in common shareholders' equity (the 1-year CAGR variant). |
| `common_equity_cagr_3y` | ratio | no | 3-year compound annual growth rate of common shareholders' equity. |
| `common_equity_cagr_5y` | ratio | no | 5-year compound annual growth rate of common shareholders' equity. |
| `common_equity_cagr_7y` | ratio | no | 7-year compound annual growth rate of common shareholders' equity. |
| `common_equity_cagr_10y` | ratio | no | 10-year compound annual growth rate of common shareholders' equity. |
| `bvps_cagr_1y` | ratio | no | Year-over-year growth in book value per share (the 1-year CAGR variant). |
| `bvps_cagr_3y` | ratio | no | 3-year compound annual growth rate of book value per share. |
| `bvps_cagr_5y` | ratio | no | 5-year compound annual growth rate of book value per share. |
| `bvps_cagr_7y` | ratio | no | 7-year compound annual growth rate of book value per share. |
| `bvps_cagr_10y` | ratio | no | 10-year compound annual growth rate of book value per share. |
| `owner_earnings_cagr_1y` | ratio | no | Year-over-year growth in owner earnings (the 1-year CAGR variant). |
| `owner_earnings_cagr_3y` | ratio | no | 3-year compound annual growth rate of owner earnings. |
| `owner_earnings_cagr_5y` | ratio | no | 5-year compound annual growth rate of owner earnings. |
| `owner_earnings_cagr_7y` | ratio | no | 7-year compound annual growth rate of owner earnings. |
| `owner_earnings_cagr_10y` | ratio | no | 10-year compound annual growth rate of owner earnings. |
| `fcfps_cagr_1y` | ratio | no | Year-over-year growth in free cash flow per share (the 1-year CAGR variant). |
| `fcfps_cagr_3y` | ratio | no | 3-year compound annual growth rate of free cash flow per share. |
| `fcfps_cagr_5y` | ratio | no | 5-year compound annual growth rate of free cash flow per share. |
| `fcfps_cagr_7y` | ratio | no | 7-year compound annual growth rate of free cash flow per share. |
| `fcfps_cagr_10y` | ratio | no | 10-year compound annual growth rate of free cash flow per share. |
| `dividends_cagr_1y` | ratio | no | Year-over-year growth in dividends (the 1-year CAGR variant). |
| `dividends_cagr_3y` | ratio | no | 3-year compound annual growth rate of dividends. |
| `dividends_cagr_5y` | ratio | no | 5-year compound annual growth rate of dividends. |
| `dividends_cagr_7y` | ratio | no | 7-year compound annual growth rate of dividends. |
| `dividends_cagr_10y` | ratio | no | 10-year compound annual growth rate of dividends. |

### Sector Percentile Ranks

*22 ratios · TTM for 18 of them*

| Ratio | Unit | TTM | Description |
|-------|------|-----|-------------|
| `roic_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `roic` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `return_on_equity_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `return_on_equity` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `return_on_assets_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `return_on_assets` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `roce_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `roce` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `net_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `net_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `operating_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `operating_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `gross_profit_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `gross_profit_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `ebitda_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `ebitda_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `fcf_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `fcf_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `ocf_margin_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `ocf_margin` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `fcf_conversion_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `fcf_conversion` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `debt_to_equity_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `debt_to_equity` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `net_debt_to_ebitda_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `net_debt_to_ebitda` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `current_ratio_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `current_ratio` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `interest_coverage_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `interest_coverage` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `asset_turnover_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `asset_turnover` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `inventory_turnover_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `inventory_turnover` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `revenue_cagr_5y_sector_pctile` | percentile | no | Share of the sector's other companies with a lower `revenue_cagr_5y` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `net_income_cagr_5y_sector_pctile` | percentile | no | Share of the sector's other companies with a lower `net_income_cagr_5y` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `eps_cagr_5y_sector_pctile` | percentile | no | Share of the sector's other companies with a lower `eps_cagr_5y` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `piotroski_f_score_sector_pctile` | percentile | no | Share of the sector's other companies with a lower `piotroski_f_score` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |
| `altman_z_double_prime_sector_pctile` | percentile | yes | Share of the sector's other companies with a lower `altman_z_double_prime` on the day this figure was filed, in [0, 1] (1 = the highest value in the sector, which is not always the best one). Point-in-time: the sector in force that day and only figures filed by then, companies that vanished later included. |

---

*This catalog is generated from the live Valuein R2 manifest (`https://data.valuein.biz/v1/sample/manifest`). The underlying matching rules are proprietary — this document describes what each concept represents, not how it is detected.*
