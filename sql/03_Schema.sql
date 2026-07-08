-- Users Table Creation
CREATE TABLE Users(
	user_id INT IDENTITY(1,1) PRIMARY KEY,
	OriginalUserCode VARCHAR(30) NOT NULL UNIQUE,
    HomeCityID INT NULL
);
GO

-- Transactions Table
CREATE TABLE Transactions(
		TransactionID INT IDENTITY(1,1) PRIMARY KEY,
		SenderUserID INT NOT NULL,
		RecieverUserID INT NOT NULL,
		Amount DECIMAL(20,2) NOT NULL,
		TransactionTime DATETIME NOT NULL,
		TransactionType VARCHAR(20) NOT NULL,
		isFraud BIT NOT NULL,
		isFlaggedFraud BIT NOT NULL,
		FOREIGN KEY (SenderUserID) REFERENCES Users(user_id),
		FOREIGN KEY (RecieverUserID) REFERENCES Users(user_id)
		);

GO
-- Cities table creation
CREATE TABLE Transactions(
		TransactionID INT IDENTITY(1,1) PRIMARY KEY,
		SenderUserID INT NOT NULL,
		RecieverUserID INT NOT NULL,
		Amount DECIMAL(20,2) NOT NULL,
		TransactionTime DATETIME NOT NULL,
		TransactionType VARCHAR(20) NOT NULL,
		isFraud BIT NOT NULL,
		isFlaggedFraud BIT NOT NULL,
		FOREIGN KEY (SenderUserID) REFERENCES Users(user_id),
		FOREIGN KEY (RecieverUserID) REFERENCES Users(user_id)
		);
GO
-- Inserting cities manually
INSERT INTO Cities (CityName, Country, Latitude, Longitude)
VALUES
('Mumbai', 'India', 19.076090, 72.877426),
('Delhi', 'India', 28.704060, 77.102493),
('Bangalore', 'India', 12.971599, 77.594566),
('Chennai', 'India', 13.082680, 80.270721),
('Kolkata', 'India', 22.572645, 88.363892),
('Hyderabad', 'India', 17.385044, 78.486671),
('Pune', 'India', 18.520430, 73.856743),
('Ahmedabad', 'India', 23.022505, 72.571365),
('Jaipur', 'India', 26.912434, 75.787270),
('Lucknow', 'India', 26.846708, 80.946166);
GO

SELECT * FROM Cities
GO