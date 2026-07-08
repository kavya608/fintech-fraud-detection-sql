-- Reset in case this is being re-run
DELETE FROM Transactions;
DELETE FROM Users;

DBCC CHECKIDENT ('Users', RESEED, 0);
DBCC CHECKIDENT ('Transactions', RESEED, 0);
GO

-- Populate Users Table

INSERT INTO Users (OriginalUserCode)
SELECT DISTINCT UserCode
FROM (
    SELECT nameOrig AS UserCode FROM SampledTransactions
    UNION
    SELECT nameDest AS UserCode FROM SampledTransactions
) AS AllUsers;

SELECT COUNT(*) AS TotalUsers FROM Users;
GO

-- Populate Transactions Table

INSERT INTO Transactions (
    SenderUserID, RecieverUserID,Amount, TransactionTime, 
    TransactionType, IsFraud, IsFlaggedFraud
)
SELECT 
    u1.user_id,
    u2.user_id,
    TRY_CAST(TRY_CAST(st.amount AS FLOAT) AS DECIMAL(18,2)),
    DATEADD(SECOND, ABS(CHECKSUM(NEWID())) % 3600, DATEADD(HOUR, st.step, '2023-01-01')),
    st.type,
    CASE WHEN st.isFraud = '1' THEN 1 ELSE 0 END,
    CASE WHEN st.isFlaggedFraud = '1' THEN 1 ELSE 0 END
FROM SampledTransactions st
JOIN Users u1 ON st.nameOrig = u1.OriginalUserCode
JOIN Users u2 ON st.nameDest = u2.OriginalUserCode
WHERE TRY_CAST(TRY_CAST(st.amount AS FLOAT) AS DECIMAL(18,2)) IS NOT NULL;

SELECT COUNT(*) AS TotalTransactions FROM Transactions;
GO

--Assign a random home city to every user.


UPDATE Users
SET HomeCityID = ABS(CHECKSUM(NEWID())) % 10 + 1;

-- Assign a city to every transaction

UPDATE t
SET t.TransactionCityID = 
    CASE 
        WHEN ABS(CHECKSUM(NEWID())) % 100 < 90 THEN u.HomeCityID
        ELSE ABS(CHECKSUM(NEWID())) % 10 + 1
    END
FROM Transactions t
JOIN Users u ON t.SenderUserID = u.user_id
GO


-- Verify

SELECT COUNT(*) AS TotalTransactions FROM Transactions;
SELECT COUNT(*) AS TotalUsers FROM Users;

SELECT SenderUserID, COUNT(*) AS TxnCount
FROM Transactions
GROUP BY SenderUserID
HAVING COUNT(*) > 1
ORDER BY TxnCount DESC;

SELECT
    SUM(CASE WHEN t.TransactionCityID = u.HomeCityID THEN 1 ELSE 0 END) AS SameCityCount,
    SUM(CASE WHEN t.TransactionCityID <> u.HomeCityID THEN 1 ELSE 0 END) AS DifferentCityCount
FROM Transactions t
JOIN Users u ON t.SenderUserID = u.user_id;
GO

