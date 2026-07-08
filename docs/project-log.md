# Fraud Detection Project — Build Log

**Project:** SQL Server–based Fintech Fraud Detection system
**Dataset:** PaySim (real, research-grade mobile money fraud simulation, calibrated on real fraud patterns)
**Target roles:** SDE and Data Engineering

---

### Step 1: Project scoping and dataset choice

**What I did:**
Chose to build a fraud detection portfolio project in SQL Server, using the PaySim dataset instead of the Kaggle Credit Card Fraud dataset or the IEEE-CIS dataset.

**Why:**
PaySim has user IDs (`nameOrig`, `nameDest`), timestamps (`step`), and amounts — the exact structure needed to write genuinely advanced SQL (window-function velocity checks, self-join impossible-travel detection). The Kaggle Credit Card dataset is PCA-anonymized (no usable user/location fields), and IEEE-CIS is heavier/messier (400+ obfuscated columns), which would burn time on cleaning instead of on detection logic — the part that actually differentiates the project.

**Problem I hit + how I solved it:**
N/A — planning stage.

---

### Step 2: Schema design (planned before building)

**What I did:**
Designed a two-table core schema: `Users` (UserID, Username/OriginalUserCode, HomeCity) and `Transactions` (TransactionID, UserID, Amount, TransactionTime, City, MerchantCategory). Planned a synthetic `Cities` enrichment layer since PaySim has no location data.

**Why:**
Two tables are enough to demonstrate real SQL skill (joins, window functions) without over-engineering the schema before writing a single useful query. Location data doesn't exist in PaySim, so it needs to be added — clearly documented as a synthetic enrichment, not real data, to stay honest in the README/interviews.

---

### Step 3: Downloaded and prepared the PaySim dataset

**What I did:**
Downloaded PaySim CSV (~6.3M rows) from Kaggle, extracted it, renamed it `paysim.csv`, and placed it in `C:\SQLData\` so SQL Server's service account could reliably access it.

**Why:**
SQL Server's BULK INSERT needs a file path it (the service account, not just the Windows user) can access — `Downloads` folders sometimes cause permission issues, so a dedicated simple folder avoids that.

---

### Step 4: Created the database

**Code:**
```sql
CREATE DATABASE FraudDetectionDB;
GO
USE FraudDetectionDB;
GO
```

**Why:**
`CREATE DATABASE` sets up the container for all project tables. `GO` is an SSMS batch separator, needed here because `CREATE DATABASE` must fully complete before `USE` can switch into it.

---

### Step 5: Built the staging table

**What I did:**
Created a raw "landing zone" table (`StagingTransactions`) to hold PaySim data exactly as-is before any cleaning.

**Why:**
Standard data engineering pattern: **raw → clean**. Staging tables should accept anything and reject nothing — no `NOT NULL`, no strict types — so a single messy row doesn't kill an entire multi-million-row import. Validation rules belong in the final clean tables, applied deliberately after inspecting the real data.

**Problem I hit + how I solved it:**
Originally used strict types (`DECIMAL`, `BIT`) for balance/flag columns. PaySim contains some balance values in scientific notation (e.g. `1.29910105E7`), which `DECIMAL` can't parse during a raw bulk load. Fixed by loosening all numeric/flag columns in staging to `VARCHAR` — conversion to proper types happens later, in a controlled step where scientific notation can be handled correctly.

---

### Step 6: Loaded the CSV with BULK INSERT

**Code (final working version):**
```sql
BULK INSERT StagingTransactions
FROM 'C:\SQLData\paysim.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a',
    TABLOCK
);
```

**Why:**
`BULK INSERT` is the real-world, high-throughput way to load large files (vs. the slower point-and-click Import Wizard). `FIRSTROW = 2` skips the CSV header. `TABLOCK` takes a table-level lock, which speeds up large loads significantly.

**Problems I hit + how I solved them:**
1. **Row terminator mismatch** — Windows CSVs end lines with `\r\n`, not just `\n`. Using the wrong terminator caused the last column of every row to pick up a stray character, triggering "column too long" errors. Fixed by switching to `0x0a` (hex line-feed), after `\r\n` also had issues.
2. **Data conversion errors on numeric columns** — caused by scientific notation in balance columns, as noted in Step 5. Fixed by loosening staging column types to `VARCHAR`.

Result: all **6,362,620 rows** loaded successfully into `StagingTransactions`.

---

### Step 7: Verified the load

**Code:**
```sql
SELECT COUNT(*) AS TotalRows FROM StagingTransactions;
SELECT TOP 5 * FROM StagingTransactions;
SELECT COUNT(*) AS FraudCount FROM StagingTransactions WHERE isFraud = '1';
```

**Why:**
Never trust "success" messages alone — always verify row counts and eyeball a sample. Confirmed fraud count matched PaySim's known total (8,213 fraud rows), proving the load was clean, not just "complete."

**Note:** Saw a red squiggly "Invalid object name" warning in SSMS despite queries running correctly — this was an IntelliSense cache issue (cosmetic only), not a real SQL error, since the queries executed and returned correct data.

---

### Step 8: Built a sampled working table (`SampledTransactions`)

**What I did:**
Instead of working against the full 6.3M-row dataset, created a 323,734-row sample: **all 8,213 fraud cases preserved**, plus a random ~5% sample of non-fraud transactions (~315,521 rows).

**Why:**
Attempting to build the `Users` table directly from the full staging table caused transaction log overflow errors — a real infrastructure limit, not a logic mistake. Rather than fight it, made the deliberate engineering call to sample: standard real-world practice when prototyping against production-scale data. Fraud cases are rare (0.13% of data) and valuable, so they're kept in full; only the abundant non-fraud class is sampled down.

**Code (final working version):**
```sql
ALTER DATABASE FraudDetectionDB SET RECOVERY SIMPLE;
GO

IF OBJECT_ID('SampledTransactions', 'U') IS NOT NULL
    DROP TABLE SampledTransactions;
GO

SELECT *
INTO SampledTransactions
FROM (
    SELECT * FROM StagingTransactions WHERE isFraud = '1'
) AS FraudRows
UNION ALL
SELECT *
FROM (
    SELECT * FROM StagingTransactions TABLESAMPLE (5 PERCENT)
) AS SampledNonFraud
WHERE isFraud = '0';
GO
```

**Problems I hit + how I solved them:**
1. **Transaction log full** — a single transaction processing 12.6M rows (from a `UNION`-based approach) generated too much log activity to complete. Switched database recovery model to `SIMPLE` to prevent log bloat.
2. **`ORDER BY NEWID()` approach failed** — this method requires sorting the *entire* 6.3M-row table (to compute and sort by a random value per row) before taking the top N, which overloaded `tempdb`'s sort space and crashed with an allocation error.
3. **`ABS(CHECKSUM(NEWID())) % 100 < 5` approach returned zero rows** — a known SQL Server execution-plan quirk with `NEWID()` in this pattern, not a data or logic error.
4. **Final fix: `TABLESAMPLE (5 PERCENT)`** — SQL Server's purpose-built sampling feature. Samples at the physical data-page level, no full sort required, fast and reliable.

Result: **323,734 total rows** (8,213 fraud + ~315,521 non-fraud) — fast to query, no further log issues.

---

### Step 9: Created the clean `Users` table structure

**Code:**
```sql
CREATE TABLE Users (
    UserID INT IDENTITY(1,1) PRIMARY KEY,
    OriginalUserCode VARCHAR(30) NOT NULL UNIQUE,
    HomeCityID INT NULL
);
```

**Why:**
`UserID` is a clean auto-incrementing key used in all future detection queries. `OriginalUserCode` preserves traceability back to PaySim's original text-based IDs (e.g. `C1231006815`). `HomeCityID` stays nullable for now — filled in during the city enrichment step.

---

### Step 10 (in progress): Populate `Users` from `SampledTransactions`

**Code:**
```sql
INSERT INTO Users (OriginalUserCode)
SELECT DISTINCT UserCode
FROM (
    SELECT nameOrig AS UserCode FROM SampledTransactions
    UNION
    SELECT nameDest AS UserCode FROM SampledTransactions
) AS AllUsers;
```

**Why:**
PaySim user codes appear in two separate columns — `nameOrig` (senders) and `nameDest` (receivers). A user can appear in either or both roles. Using `UNION` (not `UNION ALL`) combines both lists while automatically removing duplicates, ensuring each real-world user is represented exactly once in the clean `Users` table. Pointed at `SampledTransactions` (not the full staging table) to avoid the transaction log issues from Step 8.

**Status:** Row count confirmation pending.

---

### Step 11: Created the clean `Transactions` table structure

**Code:**
```sql
CREATE TABLE Transactions (
    TransactionID INT IDENTITY(1,1) PRIMARY KEY,
    SenderUserID INT NOT NULL,
    ReceiverUserID INT NOT NULL,
    Amount DECIMAL(18,2) NOT NULL,
    TransactionTime DATETIME NOT NULL,
    TransactionType VARCHAR(20) NOT NULL,
    IsFraud BIT NOT NULL,
    IsFlaggedFraud BIT NOT NULL,
    FOREIGN KEY (SenderUserID) REFERENCES Users(UserID),
    FOREIGN KEY (ReceiverUserID) REFERENCES Users(UserID)
);
```

**Why:**
Now that we control the conversion process ourselves, we can safely enforce real, strict types (`DECIMAL`, `DATETIME`, `BIT`) — the opposite philosophy from the staging table on purpose. `FOREIGN KEY` constraints on both `SenderUserID` and `ReceiverUserID` enforce relational integrity: every transaction must reference a real, existing user. This turns the schema from a flat spreadsheet into a genuine relational design.

---

### Step 12: Populated `Transactions` from `SampledTransactions`

**What I did:**
Converted PaySim's raw sender/receiver text codes into clean numeric `UserID`s, converted the abstract `step` time-counter into a real `DATETIME`, and converted text-based amounts into proper `DECIMAL` values — all in a single INSERT/SELECT query.

**Why:**
- **Double join on `Users`:** PaySim only has text codes (`nameOrig`, `nameDest`) in the sample data, not clean numeric IDs. To resolve both the sender's and receiver's numeric `UserID` in the same row, `Users` is joined **twice** — once aliased as `u1` (matched on `nameOrig`, giving the sender's ID) and once aliased as `u2` (matched on `nameDest`, giving the receiver's ID). This is a standard real-world pattern for resolving two different roles that point to the same underlying table (e.g. "manager" and "employee" both referencing an `Employees` table).
- **Time conversion:** `DATEADD(HOUR, step, '2023-01-01')` turns PaySim's abstract hour-counter into a real, usable timestamp, anchored to an arbitrary but clearly documented start date (PaySim doesn't specify real calendar dates).
- **Flag conversion:** `CASE WHEN ... THEN 1 ELSE 0 END` converts PaySim's text `'1'`/`'0'` flags into real `BIT` values.

**Code (final working version):**
```sql
INSERT INTO Transactions (
    SenderUserID, ReceiverUserID, Amount, TransactionTime, 
    TransactionType, IsFraud, IsFlaggedFraud
)
SELECT 
    u1.UserID,
    u2.UserID,
    TRY_CAST(TRY_CAST(st.amount AS FLOAT) AS DECIMAL(18,2)),
    DATEADD(HOUR, st.step, '2023-01-01'),
    st.type,
    CASE WHEN st.isFraud = '1' THEN 1 ELSE 0 END,
    CASE WHEN st.isFlaggedFraud = '1' THEN 1 ELSE 0 END
FROM SampledTransactions st
JOIN Users u1 ON st.nameOrig = u1.OriginalUserCode
JOIN Users u2 ON st.nameDest = u2.OriginalUserCode
WHERE TRY_CAST(TRY_CAST(st.amount AS FLOAT) AS DECIMAL(18,2)) IS NOT NULL;
```

**Problems I hit + how I solved them:**
1. **556 rows failed to insert — "Cannot insert NULL into column 'Amount'".** Diagnosed with a `TRY_CAST(...) IS NULL` filter, which revealed the actual bad values (e.g. `3.132095469E7`) — these were valid numbers written in **scientific notation**, which plain `TRY_CAST(... AS DECIMAL)` cannot parse directly (a correction to an earlier assumption that `TRY_CAST` handled this format directly — it doesn't).
2. **Fix: cast through `FLOAT` first.** `FLOAT` natively understands scientific notation. Using a nested conversion — `TRY_CAST(TRY_CAST(amount AS FLOAT) AS DECIMAL(18,2))` — correctly parses the value as text → float → precise decimal. Re-checking afterward showed **0 rows** still unparseable, confirming every original value was valid, just in a format the direct decimal cast couldn't read.
3. **Built a `RejectedTransactions` table** to formally capture any rows that fail this conversion (even though it ended up empty this time) — documents that a data-quality check was explicitly performed, rather than leaving no evidence the check happened at all.

**Result:** All 323,734 rows from `SampledTransactions` successfully inserted into `Transactions`, with 0 rejected rows.

---

## Key engineering decisions worth highlighting in interviews

- Used a **staging → clean** table pattern (raw ingestion separate from validated final schema)
- Used **BULK INSERT** for high-throughput CSV ingestion, not the GUI import wizard
- Diagnosed and fixed real bulk-load issues: row terminator mismatches, scientific-notation type conflicts
- Made a deliberate, defensible **sampling decision** to manage scale on local hardware, while preserving 100% of the rare fraud class
- Solved a transaction-log overflow issue via recovery model configuration and switched sampling method (`ORDER BY NEWID()` → `TABLESAMPLE`) after hitting real performance limits
- Used `UNION` correctly to deduplicate users appearing in multiple transaction roles (sender and receiver)
- Resolved two different roles (sender/receiver) pointing to the same table by joining `Users` twice in one query with aliases — same pattern used for things like manager/employee hierarchies in real schemas
- Diagnosed and fixed a scientific-notation parsing issue by casting through `FLOAT` before `DECIMAL`, rather than assuming a direct cast would handle it
- Built a `RejectedTransactions` table as a transparent, documented record of the data-quality check performed during transformation, rather than silently dropping or silently accepting bad values
