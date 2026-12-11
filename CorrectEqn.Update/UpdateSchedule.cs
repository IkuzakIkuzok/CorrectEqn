using System;

namespace CorrectEqn.Update;

public static class UpdateSchedule
{
    public static readonly TimeSpan Interval = TimeSpan.FromHours(24);

    public static bool IsDue(DateTime? lastCheckUtc, DateTime nowUtc) =>
        lastCheckUtc == null || lastCheckUtc > nowUtc || nowUtc - lastCheckUtc.Value >= Interval;
}
