using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace CorrectEqn.Core.Latex;

internal static class LatexColor
{
    private static readonly Dictionary<string, string> Names = new(StringComparer.Ordinal)
    {
        ["red"] = "FF0000", ["green"] = "00FF00", ["blue"] = "0000FF",
        ["brown"] = "BF8040", ["lime"] = "BFFF00", ["orange"] = "FF8000",
        ["pink"] = "FFBFBF", ["purple"] = "BF0040", ["teal"] = "008080",
        ["violet"] = "800080", ["cyan"] = "00FFFF", ["magenta"] = "FF00FF",
        ["yellow"] = "FFFF00", ["olive"] = "808000", ["black"] = "000000",
        ["darkgray"] = "404040", ["gray"] = "808080", ["lightgray"] = "BFBFBF", ["white"] = "FFFFFF",
    };

    internal static string? Parse(string? model, string values)
    {
        if (model is null) return Names.TryGetValue(values, out var named) ? named : null;
        if (model == "HTML") return Regex.IsMatch(values, @"\A[0-9a-fA-F]{6}\z") ? values.ToUpperInvariant() : null;
        if (model is not ("rgb" or "RGB" or "gray")) return null;
        var components = values.Split(',');
        if (components.Length != (model == "gray" ? 1 : 3)) return null;
        var converted = components.Select(component => Component(component.Trim(), model == "RGB")).ToArray();
        if (converted.Any(component => component is null)) return null;
        return model == "gray" ? string.Concat(Enumerable.Repeat(converted[0], 3)) : string.Concat(converted);
    }

    private static string? Component(string text, bool integer)
    {
        if (!Regex.IsMatch(text, integer ? @"\A[0-9]+\z" : @"\A(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)\z")) return null;
        if (!decimal.TryParse(text, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var value)
            || value > (integer ? 255 : 1)) return null;
        var component = integer ? (int)value : (int)decimal.Floor((value * 255) + 0.5m);
        return component.ToString("X2", CultureInfo.InvariantCulture);
    }
}
