-- Loading SampledTransactions


IF OBJECT_ID('SampledTransactions', 'U') IS NOT NULL DROP TABLE SampledTransactions;
IF OBJECT_ID('SelectedSenders', 'U') IS NOT NULL DROP TABLE SelectedSenders;
IF OBJECT_ID('AllNonFraudSenders', 'U') IS NOT NULL DROP TABLE AllNonFraudSenders;

SELECT DISTINCT nameOrig
INTO AllNonFraudSenders
FROM StagingTransactions
WHERE isFraud = '0';

SELECT COUNT(*) AS TotalDistinctSenders FROM AllNonFraudSenders;


SELECT TOP 50000 nameOrig
INTO SelectedSenders
FROM AllNonFraudSenders
ORDER BY NEWID();

SELECT COUNT(*) AS SendersPicked FROM SelectedSenders;


SELECT *
INTO SampledTransactions
FROM (
    SELECT * FROM StagingTransactions WHERE isFraud = '1'
) AS FraudRows
UNION ALL
SELECT st.*
FROM StagingTransactions st
JOIN SelectedSenders ss ON st.nameOrig = ss.nameOrig
WHERE st.isFraud = '0';

SELECT COUNT(*) AS TotalSampled,
       SUM(CASE WHEN isFraud = '1' THEN 1 ELSE 0 END) AS FraudRows
FROM SampledTransactions;
GO