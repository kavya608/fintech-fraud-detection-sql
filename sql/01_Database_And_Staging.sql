CREATE DATABASE FraudDetectionDB;
GO

USE FraudDetectionDB;
GO

--Use SIMPLE recovery mode to avoid transaction log overflow
--during large bulk operations later in the pipeline.

ALTER DATABASE FraudDetectionDB SET RECOVERY SIMPLE;
GO

-- Staging table: intentionally loose types (VARCHAR for
--everything numeric/flag-based). PaySim contains some
--balance values in scientific notation (e.g. 3.13E7),
--which strict DECIMAL/BIT types cannot parse during a
--raw bulk load. Cleaning/typing happens later, deliberately,
--in the transform step -- not here.

Create Table StagingTransactions(
	step INT,
	typr VARCHAR(20),
	amount DECIMAL(18,2),
	nameOrig VARCHAR(30),
	oldbalanceOrig DECIMAL(18,2),
	NewbalanceOrig DECIMAL(18,2),
	nameDest VARCHAR(30),
	oldbalanceDest DECIMAL(18,2),
	newbalanceDest DECIMAL(18,2),
	isFraud BIT,
	isFlaggedFraud BIT
	);
GO


--Bulk load the CSV

BULK INSERT StagingTransactions
FROM 'C:\Users\NIVAS\Downloads\paysim.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a',
    TABLOCK
);
GO

-- Verifying the load
SELECT COUNT(*) AS TotalRows FROM StagingTransactions;
SELECT TOP 5 * FROM StagingTransactions;
SELECT COUNT(*) AS FraudCount FROM StagingTransactions WHERE isFraud = '1';
GO