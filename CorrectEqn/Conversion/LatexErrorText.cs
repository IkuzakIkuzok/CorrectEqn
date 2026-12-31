#nullable enable
using CorrectEqn.Core;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows.Forms;

namespace CorrectEqn.Conversion;

internal static class LatexErrorText
{
    internal static bool ConfirmCorrection(EquationCorrection correction)
    {
        var strings = UiStrings.Current;
        var count = correction.Positions.Count;
        var change = count == 1
            ? string.Format(strings.CorrectionOne, correction.Original, correction.Replacement)
            : string.Format(strings.CorrectionMany, correction.Original, correction.Replacement, count);
        return Messages.Ask(strings.CorrectionIntro + "\n\n" + change + "\n" + strings.CorrectionNote + "\n"
            + strings.CorrectionQuestion, MessageBoxDefaultButton.Button2);
    }

    internal static bool ConfirmApproximation(ApproximateConversion conversion)
    {
        var lines = conversion.Approximations.Select(entry =>
            entry.Original + " → " + (entry.Kind switch
            {
                ApproximationKind.StyleSizeOnly => UiStrings.Current.ApproximationStyleSizeOnly,
                ApproximationKind.StyleSizePartly => UiStrings.Current.ApproximationStyleSizePartly,
                ApproximationKind.StyleNotApplied => UiStrings.Current.ApproximationStyleNotApplied,
                ApproximationKind.OperatorSizeNotApplied => UiStrings.Current.ApproximationOperatorSizeNotApplied,
                _ => entry.Replacement.Length == 0 ? UiStrings.Current.ApproximationRemoved : entry.Replacement,
            }));
        var message = UiStrings.Current.ApproximationIntro + "\n\n"
            + string.Join("\n", lines);
        if (conversion.Approximations.Any(entry => entry.Command is @"\color" or @"\textcolor"))
            message += "\n\n" + UiStrings.Current.ApproximationColor;
        message += "\n" + UiStrings.Current.ApproximationQuestion;
        return Messages.Ask(message);
    }

    internal static string Describe(LatexConversionException exception, string source, LatexOrigin origin,
        IReadOnlyList<string>? suggestions = null) =>
        Message(exception, origin, suggestions) + "\n" + ErrorContext(source, exception.Position);

    internal static string Message(LatexConversionException exception, LatexOrigin origin,
        IReadOnlyList<string>? suggestions = null) =>
        exception.Kind switch
        {
            LatexErrorKind.DuplicateLabel => string.Format(UiStrings.Current.DuplicateLabel, exception.Detail),
            LatexErrorKind.LabelTooLong => string.Format(UiStrings.Current.LabelTooLong, exception.Detail),
            LatexErrorKind.Empty => origin switch
            {
                LatexOrigin.Clipboard => UiStrings.Current.PasteEmpty,
                LatexOrigin.Editor => UiStrings.Current.EditorEmpty,
                _ => UiStrings.Current.Empty,
            },
            LatexErrorKind.UnsupportedColor => string.Format(UiStrings.Current.UnsupportedColor, exception.Detail),
            LatexErrorKind.UnsupportedCommand when suggestions is { Count: > 0 } =>
                string.Format(UiStrings.Current.UnsupportedCommandSuggestions, exception.Detail,
                    string.Join(UiStrings.Current.SuggestionSeparator, suggestions)),
            LatexErrorKind.UnsupportedEnvironment when suggestions is { Count: > 0 } =>
                string.Format(UiStrings.Current.UnsupportedEnvironmentSuggestions, exception.Detail,
                    string.Join(UiStrings.Current.SuggestionSeparator, suggestions)),
            LatexErrorKind.UnsupportedCommand => string.Format(UiStrings.Current.UnsupportedCommand, exception.Detail),
            LatexErrorKind.UnsupportedEnvironment => string.Format(UiStrings.Current.UnsupportedEnvironment, exception.Detail),
            LatexErrorKind.UnbalancedGroup => UiStrings.Current.UnbalancedGroup,
            LatexErrorKind.MissingArgument => string.Format(UiStrings.Current.MissingArgument, exception.Detail),
            LatexErrorKind.UnclosedOptionalArgument => string.Format(UiStrings.Current.UnclosedOptionalArgument, exception.Detail),
            LatexErrorKind.UnclosedDelimiter => string.Format(UiStrings.Current.UnclosedDelimiter, exception.Detail),
            LatexErrorKind.InvalidDelimiter => UiStrings.Current.InvalidDelimiter,
            LatexErrorKind.DoubleScript => UiStrings.Current.DoubleScript,
            LatexErrorKind.MisplacedToken => UiStrings.Current.MisplacedToken,
            LatexErrorKind.DisplayEnvironmentNotAlone => UiStrings.Current.DisplayEnvironmentNotAlone,
            LatexErrorKind.DisplayRequiresWholeParagraph => origin switch
            {
                LatexOrigin.Clipboard => UiStrings.Current.PasteDisplayRequiresWholeParagraph,
                LatexOrigin.Editor => UiStrings.Current.EditorDisplayRequiresWholeParagraph,
                _ => UiStrings.Current.DisplayRequiresWholeParagraph,
            },
            LatexErrorKind.MacroExpansionLimit => UiStrings.Current.MacroExpansionLimit,
            LatexErrorKind.NestingLimit => UiStrings.Current.NestingLimit,
            LatexErrorKind.EmptyEquation => UiStrings.Current.EmptyEquation,
            _ => exception.Message,
        };

    internal static string ErrorContext(string source, int errorPosition)
    {
        var position = Math.Max(0, Math.Min(errorPosition, source.Length));
        var start = Math.Max(0, position - 20);
        return source.Substring(start, position - start) + UiStrings.Current.ErrorPositionMarker
            + source.Substring(position, Math.Min(20, source.Length - position));
    }
}
