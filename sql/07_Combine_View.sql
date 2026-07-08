IF OBJECT_ID('FlaggedTransactions', 'V') IS NOT NULL DROP VIEW FlaggedTransactions;
GO

CREATE VIEW FlaggedTransactions AS

-- Rule 1: Velocity check
SELECT 
    t.TransactionID,
    t.SenderUserID,
    t.Amount,
    t.TransactionTime,
    'Velocity: Rapid repeat transactions' AS FlagReason,
    CAST(DATEDIFF(MINUTE, g.PreviousTransactionTime, t.TransactionTime) AS VARCHAR(20)) AS FlagDetail
FROM Transactions t
JOIN (
    SELECT 
        TransactionID,
        SenderUserID,
        TransactionTime,
        LAG(TransactionTime) OVER (PARTITION BY SenderUserID ORDER BY TransactionTime) AS PreviousTransactionTime
    FROM Transactions
) g ON t.TransactionID = g.TransactionID
WHERE DATEDIFF(MINUTE, g.PreviousTransactionTime, t.TransactionTime) < 5

UNION ALL

-- Rule 2: Impossible travel
SELECT 
    t1.TransactionID,
    t1.SenderUserID,
    t1.Amount,
    t1.TransactionTime,
    'Impossible travel: city change too fast' AS FlagReason,
    CAST(DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) AS VARCHAR(20)) + ' min gap, city changed' AS FlagDetail
FROM Transactions t1
JOIN Transactions t2 
    ON t1.SenderUserID = t2.SenderUserID
    AND t1.TransactionID < t2.TransactionID
    AND t2.TransactionTime > t1.TransactionTime
WHERE t1.TransactionCityID <> t2.TransactionCityID
AND DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) < 60

UNION ALL

-- Rule 3: Amount anomaly
SELECT 
    TransactionID,
    SenderUserID,
    Amount,
    TransactionTime,
    'Amount anomaly: unusually large for this user' AS FlagReason,
    CAST(ROUND((Amount - UserAvgAmount) / NULLIF(UserStdDevAmount, 0), 2) AS VARCHAR(20)) + ' std deviations above average' AS FlagDetail
FROM (
    SELECT 
        TransactionID,
        SenderUserID,
        Amount,
        TransactionTime,
        AVG(Amount) OVER (PARTITION BY SenderUserID) AS UserAvgAmount,
        STDEV(Amount) OVER (PARTITION BY SenderUserID) AS UserStdDevAmount
    FROM Transactions
) a
WHERE UserStdDevAmount IS NOT NULL
AND (Amount - UserAvgAmount) / NULLIF(UserStdDevAmount, 0) > 3;




SELECT FlagReason, COUNT(*) AS Count
FROM FlaggedTransactions
GROUP BY FlagReason;

SELECT TOP 10 * FROM FlaggedTransactions ORDER BY TransactionTime DESC;