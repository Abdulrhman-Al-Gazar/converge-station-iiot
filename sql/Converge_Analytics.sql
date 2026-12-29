/*
  Converge Station - analytics from SQL history (read only: SELECT only, changes nothing)
  Run in SSMS: F5 runs all, three result grids appear.
  Baseline: line 1 = 7785 ms, line 2 = 15178 ms (settle 500 ms). Limit = 130 %.
*/
USE ConvergeDB;
GO

-- ===== 1. Micro-batch KPIs: last 30 minutes of the latest run (descriptive + predictive) =====
DECLARE @run VARCHAR(30), @end DATETIME2(3), @from DATETIME2(3);
SELECT TOP 1 @run = RunId, @end = EventTimeUtc FROM dbo.PalletEvents ORDER BY PalletEventId DESC;
SET @from = DATEADD(MINUTE, -30, @end);

WITH StateSpan AS (          -- every state lasts until the next event
    SELECT StateId, EventTimeUtc AS T0,
           COALESCE(LEAD(EventTimeUtc) OVER (ORDER BY StateEventId), @end) AS T1
    FROM dbo.StateEvents
    WHERE RunId = @run
), Clipped AS (              -- keep only the part inside the window
    SELECT StateId,
           CASE WHEN T0 < @from THEN @from ELSE T0 END AS T0,
           CASE WHEN T1 > @end THEN @end ELSE T1 END AS T1
    FROM StateSpan
    WHERE T0 < @end AND T1 > @from
), TimeSums AS (             -- 5, 13, 14 = simulation paused, not planned time
    SELECT SUM(CASE WHEN StateId = 6 THEN DATEDIFF(MILLISECOND, T0, T1) ELSE 0 END) AS ExecMs,
           SUM(CASE WHEN StateId NOT IN (5, 13, 14) THEN DATEDIFF(MILLISECOND, T0, T1) ELSE 0 END) AS PlannedMs
    FROM Clipped
), Pallets AS (
    SELECT COUNT(*) AS Pallets,
           SUM(MissedBefore) AS Missed,
           SUM(CASE LineId WHEN 1 THEN 7785 WHEN 2 THEN 15178 ELSE 0 END) AS IdealMs
    FROM dbo.PalletEvents
    WHERE RunId = @run AND EventTimeUtc > @from AND EventTimeUtc <= @end
), LastCycles AS (           -- last 8 good pallets of line 2, X = 1 is the oldest
    SELECT CAST(9 - R AS FLOAT) AS X, CAST(CycleTimeMs AS FLOAT) AS Y
    FROM (SELECT CycleTimeMs, ROW_NUMBER() OVER (ORDER BY PalletEventId DESC) AS R
          FROM dbo.PalletEvents
          WHERE RunId = @run AND LineId = 2 AND QualityFlag = 'GOOD') AS Q
    WHERE R <= 8
), Trend AS (                -- least squares line
    SELECT COUNT(*) AS N, AVG(X) AS Mx, AVG(Y) AS My, MAX(X) AS Xmax,
           (COUNT(*) * SUM(X * Y) - SUM(X) * SUM(Y)) / NULLIF(COUNT(*) * SUM(X * X) - SUM(X) * SUM(X), 0) AS Slope
    FROM LastCycles
)
SELECT @run AS RunId, p.Pallets, p.Missed,
       ROUND(100.0 * t.ExecMs / NULLIF(t.PlannedMs, 0), 1) AS Availability_Pct,
       ROUND(100.0 * p.IdealMs / NULLIF(t.ExecMs, 0), 1) AS Performance_Pct,
       ROUND(100.0 * p.IdealMs / NULLIF(t.PlannedMs, 0), 1) AS OEE_Pct,
       ROUND((r.My + r.Slope * (r.Xmax - r.Mx)) / 1000.0, 2) AS Line2_Now_s,
       ROUND(r.Slope, 0) AS Trend_ms_per_pallet,
       CASE WHEN r.N < 5 OR r.Slope <= 20 THEN NULL
            WHEN r.My + r.Slope * (r.Xmax - r.Mx) >= 1.3 * 15178 THEN 0
            ELSE CEILING((1.3 * 15178 - (r.My + r.Slope * (r.Xmax - r.Mx))) / r.Slope) END AS RUL_Pallets
FROM Pallets AS p CROSS JOIN TimeSums AS t CROSS JOIN Trend AS r;
GO

-- ===== 2. Root cause trace: every fault, where it happened and how long it stopped us (diagnostic) =====
WITH Trace AS (
    SELECT StateEventId, RunId, StepId, ErrorId, EventTimeUtc,
           LAG(ErrorId, 1, 0) OVER (PARTITION BY RunId ORDER BY StateEventId) AS PrevError
    FROM dbo.StateEvents
)
SELECT f.EventTimeUtc AS FaultTimeUtc, f.ErrorId,
       CASE f.ErrorId WHEN 32769 THEN 'Emergency stop' WHEN 32770 THEN 'Inline path not clear'
            WHEN 32771 THEN 'Inline pallet late' WHEN 32772 THEN 'Pallet not on transfer'
            WHEN 32773 THEN 'Crossing not finished' WHEN 32774 THEN 'Discharge not finished'
            WHEN 32775 THEN 'Exit sensor blocked' ELSE 'Unknown' END AS Finding,
       f.StepId AS StepAtFault,
       (SELECT COUNT(*) FROM dbo.PalletEvents AS p WHERE p.RunId = f.RunId AND p.EventTimeUtc < f.EventTimeUtc) AS PalletsBefore,
       (SELECT MIN(s.EventTimeUtc) FROM dbo.StateEvents AS s
         WHERE s.RunId = f.RunId AND s.StateEventId > f.StateEventId AND s.StateId = 6 AND s.ErrorId = 0) AS RunningAgainUtc,
       DATEDIFF(SECOND, f.EventTimeUtc,
         (SELECT MIN(s.EventTimeUtc) FROM dbo.StateEvents AS s
           WHERE s.RunId = f.RunId AND s.StateEventId > f.StateEventId AND s.StateId = 6 AND s.ErrorId = 0)) AS Downtime_s
FROM Trace AS f
WHERE f.ErrorId <> 0 AND f.PrevError = 0
ORDER BY f.StateEventId;
GO

-- ===== 3. Effect of the wear on line 2: which part of the cycle grows? (diagnostic proof) =====
SELECT SettleTimeMs, COUNT(*) AS Pallets,
       ROUND(AVG(CAST(CycleTimeMs AS FLOAT)) / 1000.0, 2) AS Cycle_s,
       ROUND(AVG(CAST(CrossTimeMs AS FLOAT)) / 1000.0, 2) AS Transfer_s,
       ROUND(AVG(CAST(CycleTimeMs - CrossTimeMs AS FLOAT)) / 1000.0, 2) AS Rest_s
FROM dbo.PalletEvents
WHERE LineId = 2 AND QualityFlag = 'GOOD'
GROUP BY SettleTimeMs
ORDER BY SettleTimeMs;
GO
