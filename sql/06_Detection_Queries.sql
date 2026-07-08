/* ============================================================
   Detection Queries.sql 
   Purpose: The three core fraud detection queries, plus a
   combined view that unifies them into one report.
   ============================================================ */


-- RULE 1: Velocity check -- rapid repeat transactions
-- Flags a transaction that happened less than 5 minutes after
-- the same user's previous transaction. Uses LAG() to look at
-- a user's own previous transaction time without a self-join.

WITH TransactionGaps AS (
    SELECT 
        TransactionID,
        SenderUserID,
        Amount,
        TransactionTime,
        LAG(TransactionTime) OVER (
            PARTITION BY SenderUserID 
            ORDER BY TransactionTime
        ) AS PreviousTransactionTime
    FROM Transactions
)
SELECT 
    TransactionID,
    SenderUserID,
    Amount,
    TransactionTime,
    PreviousTransactionTime,
    DATEDIFF(MINUTE, PreviousTransactionTime, TransactionTime) AS MinutesSinceLastTransaction
FROM TransactionGaps
WHERE DATEDIFF(MINUTE, PreviousTransactionTime, TransactionTime) < 5
ORDER BY SenderUserID, TransactionTime;
GO

-- ============================================================
-- RULE 2: Impossible travel -- self-join
-- Flags the same user transacting in two different cities
-- within 60 minutes. t1.TransactionID < t2.TransactionID
-- prevents duplicate reversed pairs and self-pairing.
-- ============================================================

SELECT 
    t1.SenderUserID,
    t1.TransactionID AS Transaction1_ID,
    t1.TransactionTime AS Transaction1_Time,
    c1.CityName AS Transaction1_City,
    t2.TransactionID AS Transaction2_ID,
    t2.TransactionTime AS Transaction2_Time,
    c2.CityName AS Transaction2_City,
    DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) AS MinutesBetween
FROM Transactions t1
JOIN Transactions t2 
    ON t1.SenderUserID = t2.SenderUserID
    AND t1.TransactionID < t2.TransactionID
    AND t2.TransactionTime > t1.TransactionTime
JOIN Cities c1 ON t1.TransactionCityID = c1.CityID
JOIN Cities c2 ON t2.TransactionCityID = c2.CityID
WHERE t1.TransactionCityID <> t2.TransactionCityID
AND DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) < 60
ORDER BY t1.SenderUserID, t1.TransactionTime;
GO

-- ============================================================
-- RULE 3: Amount anomaly -- z-score via aggregate window functions
-- Flags a transaction more than 3 standard deviations above
-- that specific user's own average transaction amount.
-- NULLIF guards against divide-by-zero for users with only
-- one transaction (STDEV would be 0 or NULL in that case).
-- ============================================================


WITH UserAverages AS (
    SELECT 
        TransactionID,
        SenderUserID,
        Amount,
        TransactionTime,
        AVG(Amount) OVER (PARTITION BY SenderUserID) AS UserAvgAmount,
        STDEV(Amount) OVER (PARTITION BY SenderUserID) AS UserStdDevAmount
    FROM Transactions
)
SELECT 
    SenderUserID, Amount, TransactionTime, UserAvgAmount, UserStdDevAmount,
    (Amount - UserAvgAmount) / NULLIF(UserStdDevAmount, 0) AS DeviationScore
FROM UserAverages
WHERE UserStdDevAmount IS NOT NULL
AND (Amount - UserAvgAmount) / NULLIF(UserStdDevAmount, 0) > 3
ORDER BY DeviationScore DESC;
GO