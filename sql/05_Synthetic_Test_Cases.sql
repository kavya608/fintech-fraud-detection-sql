
USE FraudDetectionDB;
GO

-- ------------------------------------------------------------
-- Test set 1: Velocity fraud (rapid repeat transactions)
-- 200 random existing users, each given 3 extra transactions
-- 2 minutes apart, escalating amounts.
-- ------------------------------------------------------------
DECLARE @i INT = 1;
WHILE @i <= 200
BEGIN
    DECLARE @UserID INT = (SELECT TOP 1 user_id FROM Users ORDER BY NEWID());
    DECLARE @BaseTime DATETIME = (SELECT TOP 1 TransactionTime FROM Transactions ORDER BY NEWID());

    INSERT INTO Transactions (SenderUserID, RecieverUserID, Amount, TransactionTime, TransactionType, IsFraud, IsFlaggedFraud, TransactionCityID)
    VALUES
    (@UserID, @UserID, 5000, @BaseTime, 'TRANSFER', 0, 0, 1),
    (@UserID, @UserID, 7000, DATEADD(MINUTE, 2, @BaseTime), 'TRANSFER', 0, 0, 1),
    (@UserID, @UserID, 9000, DATEADD(MINUTE, 4, @BaseTime), 'TRANSFER', 0, 0, 1);

    SET @i = @i + 1;
END
GO

-- ------------------------------------------------------------
-- Test set 2: Impossible travel
-- 150 random existing users, each given 2 transactions 20
-- minutes apart, in two guaranteed-different random cities.
-- ------------------------------------------------------------
DECLARE @i INT = 1;
WHILE @i <= 150
BEGIN
    DECLARE @UserID INT = (SELECT TOP 1 user_id  FROM Users ORDER BY NEWID());
    DECLARE @BaseTime DATETIME = (SELECT TOP 1 TransactionTime FROM Transactions ORDER BY NEWID());
    DECLARE @City1 INT = (SELECT TOP 1 CityID FROM Cities ORDER BY NEWID());
    DECLARE @City2 INT = (SELECT TOP 1 CityID FROM Cities WHERE CityID <> @City1 ORDER BY NEWID());

    INSERT INTO Transactions (SenderUserID, RecieverUserID, Amount, TransactionTime, TransactionType, IsFraud, IsFlaggedFraud, TransactionCityID)
    VALUES
    (@UserID, @UserID, 15000, @BaseTime, 'TRANSFER', 0, 0, @City1),
    (@UserID, @UserID, 20000, DATEADD(MINUTE, 20, @BaseTime), 'TRANSFER', 0, 0, @City2);

    SET @i = @i + 1;
END
GO

-- ------------------------------------------------------------
-- Test set 3: Amount anomaly
-- 100 random existing users, each given 15 "normal" baseline
-- transactions (~500-600 range) plus 1 spike at 50,000.
-- ------------------------------------------------------------
DECLARE @i INT = 1;
WHILE @i <= 100
BEGIN
    DECLARE @UserID INT = (SELECT TOP 1 user_id FROM Users ORDER BY NEWID());
    DECLARE @BaseTime DATETIME = (SELECT TOP 1 TransactionTime FROM Transactions ORDER BY NEWID());
    DECLARE @j INT = 1;

    WHILE @j <= 15
    BEGIN
        INSERT INTO Transactions (SenderUserID, RecieverUserID, Amount, TransactionTime, TransactionType, IsFraud, IsFlaggedFraud, TransactionCityID)
        VALUES
        (@UserID, @UserID, 500 + (ABS(CHECKSUM(NEWID())) % 100), DATEADD(HOUR, @j, @BaseTime), 'PAYMENT', 0, 0, 1);

        SET @j = @j + 1;
    END

    INSERT INTO Transactions (SenderUserID, RecieverUserID, Amount, TransactionTime, TransactionType, IsFraud, IsFlaggedFraud, TransactionCityID)
    VALUES
    (@UserID, @UserID, 50000, DATEADD(HOUR, 16, @BaseTime), 'TRANSFER', 0, 0, 1);

    SET @i = @i + 1;
END
GO

SELECT COUNT(*) AS TotalTransactionsAfterSyntheticData FROM Transactions;
GO