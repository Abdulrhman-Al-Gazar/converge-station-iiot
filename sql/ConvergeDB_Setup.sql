/*
  ConvergeDB setup - Converge Station (simulation project)
  Run in SSMS with an admin login. Safe to run again: nothing is dropped, existing data stays.
  Status: not tested on a SQL Server yet. Run it, then run the check at the end.
*/
IF DB_ID(N'ConvergeDB') IS NULL
    CREATE DATABASE ConvergeDB;
GO
USE ConvergeDB;
GO

-- One row for every pallet that left through the exit
IF OBJECT_ID(N'dbo.PalletEvents', N'U') IS NULL
CREATE TABLE dbo.PalletEvents (
    PalletEventId  BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_PalletEvents PRIMARY KEY,
    RunId          VARCHAR(30)  NOT NULL,   -- new value whenever palletSeq goes back to 0
    PalletSeq      INT          NOT NULL,
    LineId         TINYINT      NOT NULL,   -- 1, 2, or 0 = unknown
    CycleTimeMs    INT          NOT NULL,
    CrossTimeMs    INT          NOT NULL,   -- 0 on the inline path
    SettleTimeMs   INT          NULL,       -- simulated wear that was active
    WasInterrupted BIT          NOT NULL,   -- E-stop or pause during the cycle
    MissedBefore   INT          NOT NULL CONSTRAINT DF_PalletEvents_Missed DEFAULT (0),
    QualityFlag    VARCHAR(20)  NOT NULL,   -- GOOD, INTERRUPTED, OUT_OF_RANGE, GAP
    EventTimeUtc   DATETIME2(3) NOT NULL CONSTRAINT DF_PalletEvents_Time DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT UQ_PalletEvents_Run_Seq UNIQUE (RunId, PalletSeq)   -- blocks duplicates
);
GO

-- One row for every change of PackML state or fault code
IF OBJECT_ID(N'dbo.StateEvents', N'U') IS NULL
CREATE TABLE dbo.StateEvents (
    StateEventId BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_StateEvents PRIMARY KEY,
    RunId        VARCHAR(30)  NOT NULL,
    StateId      TINYINT      NOT NULL,     -- 6 = Execute, 9 = Aborted ...
    StepId       SMALLINT     NOT NULL,
    ErrorId      INT          NOT NULL,     -- decimal: 16#8001 = 32769
    EventTimeUtc DATETIME2(3) NOT NULL CONSTRAINT DF_StateEvents_Time DEFAULT (SYSUTCDATETIME())
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_PalletEvents_Time')
    CREATE INDEX IX_PalletEvents_Time ON dbo.PalletEvents (EventTimeUtc) INCLUDE (LineId, CycleTimeMs, QualityFlag);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_StateEvents_Time')
    CREATE INDEX IX_StateEvents_Time ON dbo.StateEvents (EventTimeUtc) INCLUDE (StateId, ErrorId);
GO

/*
  Node-RED user: create the login nodered_user yourself first
  (SSMS > Security > Logins > New Login > SQL Server authentication), then run this script again.
  Only SELECT and INSERT are granted.
*/
IF SUSER_ID(N'nodered_user') IS NOT NULL
BEGIN
    IF USER_ID(N'nodered_user') IS NULL
        CREATE USER nodered_user FOR LOGIN nodered_user;
    GRANT SELECT, INSERT ON dbo.PalletEvents TO nodered_user;
    GRANT SELECT, INSERT ON dbo.StateEvents  TO nodered_user;
END
ELSE
    PRINT 'Login nodered_user not found: create it, then run this script again.';
GO

-- Check: baseline of every line. Compare the count with the counter in the scene.
SELECT LineId,
       COUNT(*)                               AS GoodPallets,
       AVG(CAST(CycleTimeMs AS FLOAT))/1000.0 AS AvgCycle_s,
       MIN(CycleTimeMs)/1000.0                AS MinCycle_s,
       MAX(CycleTimeMs)/1000.0                AS MaxCycle_s
FROM dbo.PalletEvents
WHERE QualityFlag = 'GOOD'
GROUP BY LineId
ORDER BY LineId;
GO
