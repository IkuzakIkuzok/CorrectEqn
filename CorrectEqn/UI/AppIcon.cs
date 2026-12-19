#nullable enable
using System;
using System.Drawing;

namespace CorrectEqn.UI;

internal static class AppIcon
{
    private static readonly Lazy<Icon> icon = new(Load);

    internal static Icon Icon => icon.Value;

    private static Icon Load()
    {
        using var stream = typeof(AppIcon).Assembly.GetManifestResourceStream("CorrectEqn.Resources.CorrectEqn.ico");
        return new Icon(stream);
    }
}
