/* ============================================================
   future_improvements.sql
   Purpose: Documented, NOT-YET-IMPLEMENTED improvements to the
   fraud detection queries. Kept separate from the working
   detection queries (06_detection_queries.sql) to make clear
   these are proposed next steps, not part of the verified,
   working pipeline.
   ============================================================ */

-- ============================================================
-- IMPROVEMENT 1: Distance-based impossible travel detection
--
-- CURRENT APPROACH (in 06_detection_queries.sql):
-- Flags a user transacting in two DIFFERENT cities within 60
-- minutes. This is a simplified proxy -- it treats all city
-- pairs as equally "impossible", regardless of how close or
-- far apart those two cities actually are.
--
-- IMPROVEMENT:
-- Use the Haversine formula to calculate the real-world
-- distance (in km) between the two cities' latitude/longitude
-- coordinates (already stored in the Cities table), then
-- compare the implied travel speed required against a
-- realistic maximum (e.g. 900 km/h, roughly commercial flight
-- speed). This turns "different city" into a genuine physical-
-- impossibility check, and would also correctly NOT flag two
-- nearby cities that could plausibly be reached by car in the
-- given time window.
-- ============================================================

SELECT
    t1.SenderUserID,
    t1.TransactionID AS Transaction1_ID,
    t2.TransactionID AS Transaction2_ID,
    DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) AS MinutesBetween,
    6371 * ACOS(
        COS(RADIANS(c1.Latitude)) * COS(RADIANS(c2.Latitude)) *
        COS(RADIANS(c2.Longitude) - RADIANS(c1.Longitude)) +
        SIN(RADIANS(c1.Latitude)) * SIN(RADIANS(c2.Latitude))
    ) AS DistanceKM
FROM Transactions t1
JOIN Transactions t2
    ON t1.SenderUserID = t2.SenderUserID
    AND t1.TransactionID < t2.TransactionID
JOIN Cities c1 ON t1.TransactionCityID = c1.CityID
JOIN Cities c2 ON t2.TransactionCityID = c2.CityID
WHERE t1.TransactionCityID <> t2.TransactionCityID
AND (6371 * ACOS(
        COS(RADIANS(c1.Latitude)) * COS(RADIANS(c2.Latitude)) *
        COS(RADIANS(c2.Longitude) - RADIANS(c1.Longitude)) +
        SIN(RADIANS(c1.Latitude)) * SIN(RADIANS(c2.Latitude))
    )) / NULLIF(DATEDIFF(MINUTE, t1.TransactionTime, t2.TransactionTime) / 60.0, 0) > 900;

-- ============================================================
-- IMPROVEMENT 2 (idea, not yet built): Precision/recall scoring
-- Since PaySim provides ground-truth IsFraud labels, a natural
-- next step is to measure how well the three detection rules
-- (individually and combined via FlaggedTransactions) actually
-- overlap with real fraud cases -- e.g.:
--
--   SELECT
--       SUM(CASE WHEN f.TransactionID IS NOT NULL AND t.IsFraud = 1 THEN 1 ELSE 0 END) AS TruePositives,
--       SUM(CASE WHEN f.TransactionID IS NOT NULL AND t.IsFraud = 0 THEN 1 ELSE 0 END) AS FalsePositives,
--       SUM(CASE WHEN f.TransactionID IS NULL AND t.IsFraud = 1 THEN 1 ELSE 0 END) AS FalseNegatives
--   FROM Transactions t
--   LEFT JOIN (SELECT DISTINCT TransactionID FROM FlaggedTransactions) f
--       ON t.TransactionID = f.TransactionID;
--
-- This would let the README state a real, quantified precision/
-- recall result instead of just "the query runs and flags rows."
-- ============================================================
