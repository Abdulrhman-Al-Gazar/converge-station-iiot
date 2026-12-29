-- أوامر العرض: قراية بس، ومش بتغيّر أي بيانات. علّم على الاستعلام واضغط F5

-- الخطوة 2: آخر حالات وأعطال (32769 = زرار الطوارئ)
SELECT TOP 5 StateId, StepId, ErrorId, EventTimeUtc
FROM ConvergeDB.dbo.StateEvents ORDER BY StateEventId DESC;

-- الخطوة 4: آخر بالتات (INTERRUPTED = دورة اتقطعت بالطوارئ)
SELECT TOP 10 PalletSeq, LineId, CycleTimeMs, CrossTimeMs, QualityFlag
FROM ConvergeDB.dbo.PalletEvents ORDER BY PalletEventId DESC;
