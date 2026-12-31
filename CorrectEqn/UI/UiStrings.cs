using CorrectEqn.Diagnostics;
using System;
using Office = Microsoft.Office.Core;

namespace CorrectEqn.UI;

internal abstract class UiStrings
{
    private static readonly Lazy<UiStrings> current = new(Create);

#if TEST_AUTOMATION
    private static UiStrings testStrings;

    internal static void UseForTests(bool japanese) => testStrings = japanese ? new Japanese() : new English();

    internal static UiStrings Current => testStrings ?? current.Value;
#else
    internal static UiStrings Current => current.Value;
#endif

    private static UiStrings Create()
    {
        try
        {
            var language = (Office.MsoLanguageID)Globals.ThisAddIn.Application.LanguageSettings.LanguageID[Office.MsoAppLanguageID.msoLanguageIDUI];
            if (language == Office.MsoLanguageID.msoLanguageIDJapanese)
                return new Japanese();
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            // Use English if Office cannot provide its display language.
        }
        return new English();
    }

    internal abstract string ConvertLabel { get; }
    internal abstract string ConvertScreenTip { get; }
    internal abstract string PasteLabel { get; }
    internal abstract string PasteScreenTip { get; }
    internal abstract string NoClipboardText { get; }
    internal abstract string ClipboardUnreadable { get; }
    internal abstract string PasteInsideEquationOrField { get; }
    internal abstract string PasteDisplayRequiresWholeParagraph { get; }
    internal abstract string PasteEmpty { get; }
    internal abstract string PasteDisplayWithShapeAnchor { get; }
    internal abstract string EditorLabel { get; }
    internal abstract string EditorScreenTip { get; }
    internal abstract string EditorWindowTitle { get; }
    internal abstract string EditorInsertButton { get; }
    internal abstract string EditorEditTitle { get; }
    internal abstract string EditorReplaceButton { get; }
    internal abstract string EditorEmptyReplacement { get; }
    internal abstract string EditorReferencedLabel { get; }
    internal abstract string ReplaceKeepsLabelWhileTracking { get; }
    internal abstract string EditorMultipleEquations { get; }
    internal abstract string EditorTrackedEquation { get; }
    internal abstract string EditorCommentedEquation { get; }
    internal abstract string PasteMultipleEquations { get; }
    internal abstract string PasteTrackedEquation { get; }
    internal abstract string PasteCommentedEquation { get; }
    internal abstract string EditorNotWritable { get; }
    internal abstract string EditorMacroNotWritable { get; }
    internal abstract string EditorEmpty { get; }
    internal abstract string EditorDisplayRequiresWholeParagraph { get; }
    internal abstract string EditorInsideEquationOrField { get; }
    internal abstract string EditorDisplayWithShapeAnchor { get; }
    internal abstract string EditorErrorAt { get; }
    internal abstract string EditorApproximationAt { get; }
    internal abstract string EditorCorrectionAt { get; }
    internal abstract string EditorAppearanceIgnored { get; }
    internal abstract string EditorAppearanceUnreadable { get; }
    internal abstract string EditorRestoredNotice { get; }
    internal abstract string EditorDiscardQuestion { get; }
    internal abstract string EditorFindWhat { get; }
    internal abstract string EditorReplaceWith { get; }
    internal abstract string EditorMatchCase { get; }
    internal abstract string EditorTextMode { get; }
    internal abstract string EditorStructureMode { get; }
    internal abstract string EditorFindPrevious { get; }
    internal abstract string EditorFindNext { get; }
    internal abstract string EditorReplaceOne { get; }
    internal abstract string EditorReplaceAll { get; }
    internal abstract string EditorCloseFind { get; }
    internal abstract string EditorFromStart { get; }
    internal abstract string EditorFromEnd { get; }
    internal abstract string EditorNotFound { get; }
    internal abstract string EditorUnsafe { get; }
    internal abstract string EditorReplaced { get; }
    internal abstract string EditorSkipped { get; }
    internal abstract string EditorNotAnEquation { get; }
    internal abstract string EditorTextUnreadable { get; }
    internal abstract string EditorFindUnreadable { get; }
    internal abstract string EditorReplacementUnreadable { get; }
    internal abstract string EditorMenuUndo { get; }
    internal abstract string EditorMenuRedo { get; }
    internal abstract string EditorMenuCut { get; }
    internal abstract string EditorMenuCopy { get; }
    internal abstract string EditorMenuPaste { get; }
    internal abstract string EditorMenuDelete { get; }
    internal abstract string EditorMenuSelectAll { get; }
    internal abstract string MacrosLabel { get; }
    internal abstract string MacrosScreenTip { get; }
    internal abstract string LabelsLabel { get; }
    internal abstract string LabelsScreenTip { get; }
    internal abstract string LabelsWindowTitle { get; }
    internal abstract string NoEquationAtCursor { get; }
    internal abstract string NoNumberedEquation { get; }
    internal abstract string NoLabel { get; }
    internal abstract string AddLabelButton { get; }
    internal abstract string AddLabelTitle { get; }
    internal abstract string AddLabelPrompt { get; }
    internal abstract string RenameLabelButton { get; }
    internal abstract string RenameLabelTitle { get; }
    internal abstract string RenameLabelPrompt { get; }
    internal abstract string RenameUndoEntry { get; }
    internal abstract string RenameWhileTracking { get; }
    internal abstract string RenameTrackedChanges { get; }
    internal abstract string RenameOtherFields { get; }
    internal abstract string Ok { get; }
    internal abstract string Cancel { get; }
    internal abstract string LabelUndoEntry { get; }
    internal abstract string EmptyLabel { get; }
    internal abstract string LabelNotReferable { get; }
    internal abstract string LabelInComment { get; }
    internal abstract string CopyEqref { get; }
    internal abstract string CopyRef { get; }
    internal abstract string Close { get; }
    internal abstract string UndoEntry { get; }
    internal abstract string SelectionNotPlainText { get; }
    internal abstract string NoMathAtCursor { get; }
    internal abstract string ReferenceUndefined { get; }
    internal abstract string AutomaticNumberOutsideMainText { get; }
    internal abstract string ConversionInComment { get; }
    internal abstract string ConversionUnavailable { get; }
    internal abstract string UnstablePageBreak { get; }
    internal abstract string InsertionRefused { get; }
    internal abstract string CoveredControlTracked { get; }
    internal abstract string DisplayInContentControl { get; }
    internal abstract string LabelAlreadyUsed { get; }
    internal abstract string DuplicateLabel { get; }
    internal abstract string LabelTooLong { get; }
    internal abstract string Empty { get; }
    internal abstract string UnsupportedColor { get; }
    internal abstract string UnsupportedCommand { get; }
    internal abstract string UnsupportedEnvironment { get; }
    internal abstract string UnsupportedCommandSuggestions { get; }
    internal abstract string UnsupportedEnvironmentSuggestions { get; }
    internal abstract string SuggestionSeparator { get; }
    internal abstract string UnbalancedGroup { get; }
    internal abstract string MissingArgument { get; }
    internal abstract string UnclosedOptionalArgument { get; }
    internal abstract string UnclosedDelimiter { get; }
    internal abstract string InvalidDelimiter { get; }
    internal abstract string DoubleScript { get; }
    internal abstract string MisplacedToken { get; }
    internal abstract string DisplayEnvironmentNotAlone { get; }
    internal abstract string RevisionsWithTrackingOff { get; }
    internal abstract string RevisionsInOriginalView { get; }
    internal abstract string RevisionsNotSupported { get; }
    internal abstract string DisplayRequiresWholeParagraph { get; }
    internal abstract string DisplayWithShapeAnchor { get; }
    internal abstract string MacroExpansionLimit { get; }
    internal abstract string NestingLimit { get; }
    internal abstract string EmptyEquation { get; }
    internal abstract string ErrorPositionMarker { get; }
    internal abstract string UnexpectedError { get; }
    internal abstract string ApproximationIntro { get; }
    internal abstract string ApproximationRemoved { get; }
    internal abstract string ApproximationStyleSizeOnly { get; }
    internal abstract string ApproximationStyleSizePartly { get; }
    internal abstract string ApproximationStyleNotApplied { get; }
    internal abstract string ApproximationOperatorSizeNotApplied { get; }
    internal abstract string ApproximationColor { get; }
    internal abstract string ApproximationQuestion { get; }
    internal abstract string CorrectionIntro { get; }
    internal abstract string CorrectionOne { get; }
    internal abstract string CorrectionMany { get; }
    internal abstract string CorrectionNote { get; }
    internal abstract string CorrectionQuestion { get; }
    internal abstract string MacroCannotOpen { get; }
    internal abstract string MacroErrorAtLine { get; }
    internal abstract string MacroCannotRead { get; }
    internal abstract string MacroTemplate { get; }

    internal abstract string UpdateLabel { get; }
    internal abstract string UpdateScreenTip { get; }
    internal abstract string UpdateNotInstalled { get; }
    internal abstract string UpdateCheckFailed { get; }
    internal abstract string UpdateUpToDate { get; }
    internal abstract string UpdateAlreadyStaged { get; }
    internal abstract string UpdateAvailable { get; }
    internal abstract string UpdateFailed { get; }
    internal abstract string UpdateAvailableLabel { get; }
    internal abstract string UpdateAvailableScreenTip { get; }
    internal abstract string UpdateAtStartupLabel { get; }
    internal abstract string UpdateAtStartupScreenTip { get; }
    internal abstract string UpdateSettingFailed { get; }
    internal abstract string UpdateStaged { get; }

    internal abstract string HelpLabel { get; }
    internal abstract string HelpScreenTip { get; }
    internal abstract string HelpFile { get; }
    internal abstract string HelpCannotOpen { get; }

    private sealed class Japanese : UiStrings
    {
        internal override string NoLabel => "(ラベルなし)";
        internal override string AddLabelButton => "ラベルを付ける...";
        internal override string AddLabelTitle => "CorrectEqn - ラベルの追加";
        internal override string AddLabelPrompt => "式({0})にラベルを付けます。\nラベル:";
        internal override string RenameLabelButton => "ラベルを変更...";
        internal override string RenameLabelTitle => "CorrectEqn - ラベルの変更";
        internal override string RenameLabelPrompt => "式({0})のラベル {1} を変更します。\n新しいラベル:";
        internal override string RenameUndoEntry => "ラベルを変更";
        internal override string RenameWhileTracking => "変更履歴の記録中は、ラベルを変更できません。";
        internal override string RenameTrackedChanges => "数式またはその参照に変更履歴があるため、ラベル {0} を変更できません。";
        internal override string RenameOtherFields => "CorrectEqn の参照ではないフィールドがブックマーク {1} を使っているため、ラベル {0} を変更できません。";
        internal override string Ok => "OK";
        internal override string Cancel => "キャンセル";
        internal override string LabelUndoEntry => "ラベルを付ける";
        internal override string EmptyLabel => "ラベルを入力してください。";
        internal override string LabelNotReferable => @"このラベルは \ref{{…}} で参照できません: {0}";
        internal override string LabelInComment => "コメント内の数式にはラベルを付けられません。";
        internal override string UpdateLabel => "更新の確認";
        internal override string UpdateScreenTip => "GitHub で新しいバージョンを確認します";
        internal override string UpdateNotInstalled => "この CorrectEqn は install.cmd でインストールされていないため、自動更新できません。";
        internal override string UpdateCheckFailed => "更新を確認できませんでした。";
        internal override string UpdateUpToDate => "最新のバージョン ({0}) を使用しています。";
        internal override string UpdateAlreadyStaged => "バージョン {0} はダウンロード済みです。Word を再起動すると使えます。";
        internal override string UpdateAvailable => "新しいバージョン {0} があります (現在 {1})。\n更新しますか? Word の次回起動時から使えます。";
        internal override string UpdateFailed => "更新できませんでした。インストール済みのファイルは変更していません。";
        internal override string UpdateAvailableLabel => "更新があります";
        internal override string UpdateAvailableScreenTip => "バージョン {0} があります。クリックして更新します";
        internal override string UpdateAtStartupLabel => "起動時に確認";
        internal override string UpdateAtStartupScreenTip => "Word の起動時に新しいバージョンを確認します (24 時間に 1 回まで)";
        internal override string UpdateSettingFailed => "設定を保存できませんでした。";
        internal override string UpdateStaged => "バージョン {0} をダウンロードしました。Word を再起動すると使えます。";
        internal override string HelpLabel => "ヘルプ";
        internal override string HelpScreenTip => "使い方の説明 (ユーザーガイド) をブラウザーで開きます";
        internal override string HelpFile => "docs/USAGE.ja.md";
        internal override string HelpCannotOpen => "ブラウザーでユーザーガイドを開けませんでした。";
        internal override string ConvertLabel => "LaTeX → 数式";
        internal override string ConvertScreenTip => "選択した LaTeX を Word の数式に変換します";
        internal override string PasteLabel => "LaTeX を貼り付け";
        internal override string PasteScreenTip => "クリップボードの LaTeX を Word の数式に変換して貼り付けます";
        internal override string NoClipboardText => "クリップボードに貼り付けられるテキストがありません。";
        internal override string ClipboardUnreadable => "クリップボードを読み取れませんでした。もう一度試してください。";
        internal override string PasteInsideEquationOrField => "数式やフィールドの中には貼り付けられません。";
        internal override string PasteDisplayRequiresWholeParagraph => "別行立て数式は、空の段落にカーソルを置くか段落全体を選択してから貼り付けてください。";
        internal override string PasteEmpty => "貼り付ける LaTeX がありません。";
        internal override string PasteDisplayWithShapeAnchor => "図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから貼り付けてください。";
        internal override string EditorLabel => "LaTeX エディタ";
        internal override string EditorScreenTip => "LaTeX を書いて、カーソル位置に数式として挿入するエディタを開きます";
        internal override string EditorWindowTitle => "LaTeX エディタ";
        internal override string EditorInsertButton => "挿入 (Ctrl+Enter)";
        internal override string EditorEditTitle => "LaTeX エディタ - 数式の編集";
        internal override string EditorReplaceButton => "置き換え (Ctrl+Enter)";
        internal override string EditorEmptyReplacement => "LaTeX を入力してください。";
        internal override string EditorReferencedLabel => "参照されているラベル {0} がなくなるため、置き換えられません。";
        internal override string ReplaceKeepsLabelWhileTracking => "変更履歴の記録中は、ラベル {0} を残したまま置き換えられません。";
        internal override string EditorMultipleEquations => "複数の数式からなる段落は、エディタで編集できません。";
        internal override string EditorTrackedEquation => "変更履歴のある数式は、エディタで編集できません。";
        internal override string EditorCommentedEquation => "コメントが付いた数式は、エディタで編集できません。";
        internal override string PasteMultipleEquations => "複数の数式からなる段落の数式は、貼り付けで置き換えられません。";
        internal override string PasteTrackedEquation => "変更履歴のある数式は、貼り付けで置き換えられません。";
        internal override string PasteCommentedEquation => "コメントが付いた数式は、貼り付けで置き換えられません。";
        internal override string EditorNotWritable => "この数式は LaTeX に戻せません（{0}）。";
        internal override string EditorMacroNotWritable => "マクロの再定義により、この数式を LaTeX から元の数式に戻せないため、編集できません。macros.tex の定義を確認してください。";
        internal override string EditorEmpty => "挿入する LaTeX を入力してください。";
        internal override string EditorDisplayRequiresWholeParagraph => "別行立て数式を挿入するには、空の段落にカーソルを置くか段落全体を選択してから、エディタを開いてください。";
        internal override string EditorInsideEquationOrField => "数式やフィールドの中には挿入できません。";
        internal override string EditorDisplayWithShapeAnchor => "図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから挿入してください。";
        internal override string EditorErrorAt => "{0} 行 {1} 文字目: {2}";
        internal override string EditorApproximationAt => "{0} 行 {1} 文字目: {2}（挿入時に置き換えを提案します）";
        internal override string EditorCorrectionAt => "{0} 行 {1} 文字目: {2}（挿入時に修正を提案します）";
        internal override string EditorAppearanceIgnored => "editor.json の次の項目は使用しませんでした: {0}";
        internal override string EditorAppearanceUnreadable => "editor.json を読み込めなかったため、既定の設定を使います。";
        internal override string EditorRestoredNotice => "この数式を挿入したときの入力を表示しています。";
        internal override string EditorDiscardQuestion => "入力した内容は失われます。エディタを閉じますか？";
        internal override string EditorFindWhat => "検索する文字列";
        internal override string EditorReplaceWith => "置換後の文字列";
        internal override string EditorMatchCase => "大文字と小文字を区別する";
        internal override string EditorTextMode => "文字列";
        internal override string EditorStructureMode => "LaTeX の構造";
        internal override string EditorFindPrevious => "前を検索(&P)";
        internal override string EditorFindNext => "次を検索(&N)";
        internal override string EditorReplaceOne => "置換(&R)";
        internal override string EditorReplaceAll => "すべて置換(&A)";
        internal override string EditorCloseFind => "検索を閉じる(&C)";
        internal override string EditorFromStart => "先頭から検索しました";
        internal override string EditorFromEnd => "末尾から検索しました";
        internal override string EditorNotFound => "見つかりません";
        internal override string EditorUnsafe => "置き換えると前後の読みが変わるため、置換しませんでした";
        internal override string EditorReplaced => "{0} 件置換しました";
        internal override string EditorSkipped => "（{0} 件は前後の読みが変わるため置換していません）";
        internal override string EditorNotAnEquation => "数式ではないため、LaTeX の構造では検索できません";
        internal override string EditorTextUnreadable => "テキストを LaTeX として読めないため、構造では検索できません（行 {0}、{1} 文字目）";
        internal override string EditorFindUnreadable => "検索する文字列を LaTeX として読めません（{0} 文字目）";
        internal override string EditorReplacementUnreadable => "置換後の文字列を LaTeX として読めません（{0} 文字目）";
        internal override string EditorMenuUndo => "元に戻す";
        internal override string EditorMenuRedo => "やり直し";
        internal override string EditorMenuCut => "切り取り";
        internal override string EditorMenuCopy => "コピー";
        internal override string EditorMenuPaste => "貼り付け";
        internal override string EditorMenuDelete => "削除";
        internal override string EditorMenuSelectAll => "すべて選択";
        internal override string MacrosLabel => "マクロ定義";
        internal override string MacrosScreenTip => "よく使うコマンドを定義するファイルを開きます";
        internal override string LabelsLabel => "ラベル";
        internal override string LabelsScreenTip => "カーソル位置の数式のラベルを表示し、ラベルを付けたり変更したりします";
        internal override string LabelsWindowTitle => "CorrectEqn";
        internal override string NoEquationAtCursor => "カーソル位置または選択範囲に数式がありません。";
        internal override string NoNumberedEquation => "番号の付いた数式がありません。ラベルは式番号に付けます。";
        internal override string CopyEqref => @"\eqref をコピー";
        internal override string CopyRef => @"\ref をコピー";
        internal override string Close => "閉じる";
        internal override string UndoEntry => "LaTeX → 数式";
        internal override string SelectionNotPlainText => "文字列のみを選択してください。";
        internal override string NoMathAtCursor => "カーソル位置に変換できる数式が見つかりません。";
        internal override string ReferenceUndefined => "ラベルが見つかりません: {0}";
        internal override string AutomaticNumberOutsideMainText => @"自動の式番号は本文でのみ使えます。番号には \tag{…} を使うか、番号の付かない * 付きの環境を使ってください。";
        internal override string ConversionInComment => "コメント内では変換できません。";
        internal override string ConversionUnavailable => "コメントの入力中、閲覧モード、または編集の制限で「フォームへの入力」が設定された文書では変換できません。";
        internal override string UnstablePageBreak => "この文書には、Word が応答しなくなることのある改ページがあります。文書を保存して閉じ、開き直してから、もう一度実行してください。";
        internal override string InsertionRefused => "Word がこの場所への挿入を許可していません。受け付けないコンテンツ コントロールの中か、編集が制限された文書です。";
        internal override string CoveredControlTracked => "変更履歴の記録中は、コンテンツ コントロール全体を囲む範囲を変換できません。変更履歴の記録をオフにしてから、もう一度実行してください。";
        internal override string DisplayInContentControl => "段落 1 つだけを囲むコンテンツ コントロールの中には、別行立て数式を置けません。Word は文書を開き直したときにインライン数式として読み込みます。コンテンツ コントロールを削除するか、インライン数式として書いてください。";
        internal override string LabelAlreadyUsed => "ラベルは既に使われています: {0}";
        internal override string DuplicateLabel => "ラベルが重複しています: {0}";
        internal override string LabelTooLong => "ラベルが長すぎます（符号化後36文字まで）: {0}";
        internal override string Empty => "変換する LaTeX が選択されていません。";
        internal override string UnsupportedColor => "対応していない色の指定です: {0}";
        internal override string UnsupportedCommand => "対応していないコマンドです: {0}";
        internal override string UnsupportedEnvironment => "対応していない環境です: {0}";
        internal override string UnsupportedCommandSuggestions => "対応していないコマンドです: {0}（候補: {1}）";
        internal override string UnsupportedEnvironmentSuggestions => "対応していない環境です: {0}（候補: {1}）";
        internal override string SuggestionSeparator => "、";
        internal override string UnbalancedGroup => "括弧（{ } / \\begin…\\end / \\left…\\right）の対応が取れていません。";
        internal override string MissingArgument => "引数が不足しています: {0}";
        internal override string UnclosedOptionalArgument => "{0} の省略可能な引数が ] で閉じられていません。{0} の直後に角括弧そのものを書くには {{[}} と書いてください。";
        internal override string UnclosedDelimiter => "開き括弧に対応する {0} がありません。";
        internal override string InvalidDelimiter => "区切り記号として使えない文字です。";
        internal override string DoubleScript => "上付き・下付きが二重になっています。{} で囲んでください。";
        internal override string MisplacedToken => "この位置には書けない記号・コマンドです。";
        internal override string DisplayEnvironmentNotAlone => @"別行立ての環境（equation、align、gather、multline）は数式全体として書いてください。環境の前後にほかの数式は書けません。ピリオドやコンマは環境の中、\end{…} の前に書きます。";
        internal override string RevisionsWithTrackingOff => "変換する LaTeX に変更履歴があります。このまま変換すると、それらの変更を承諾したことになります。変更履歴の記録をオンにするか、先に変更を承諾または元に戻してください。";
        internal override string RevisionsInOriginalView => "変更履歴の記録がオンで、「初版」の表示になっています。この表示では変換した数式が見えません。「シンプルな変更履歴/コメント」など変更後の内容が見える表示に切り替えてから変換してください。";
        internal override string RevisionsNotSupported => "変換できない種類の変更履歴が LaTeX にあります。先に変更を承諾または元に戻してください。";
        internal override string DisplayRequiresWholeParagraph => "別行立て数式は段落全体を選択してから変換してください。";
        internal override string DisplayWithShapeAnchor => "図形のアンカーがある段落には別行立て数式を置けません。図形を別の段落に固定してから変換してください。";
        internal override string MacroExpansionLimit => "マクロの展開が終わりません（自分自身を呼び出していませんか）。";
        internal override string NestingLimit => "数式の入れ子が深すぎます。";
        internal override string EmptyEquation => "この LaTeX は空の数式になります。";
        internal override string ErrorPositionMarker => "⟨ここ⟩";
        internal override string UnexpectedError => "変換中に予期しないエラーが発生しました。";
        internal override string ApproximationIntro => "このままでは変換できませんが、次のように置き換えると変換できます。";
        internal override string ApproximationRemoved => "（削除）";
        internal override string ApproximationStyleSizeOnly => "（文字の大きさだけ反映）";
        internal override string ApproximationStyleSizePartly => "（文字の大きさの変化を一部だけ反映）";
        internal override string ApproximationStyleNotApplied => "（反映されません）";
        internal override string ApproximationOperatorSizeNotApplied => "（演算子の大きさの指定は反映されません）";
        internal override string ApproximationColor => "色の指定は失われます。";
        internal override string ApproximationQuestion => "置き換えて変換しますか？";
        internal override string CorrectionIntro => "このままでは変換できませんが、次の名前を直すと変換できます。";
        internal override string CorrectionOne => "{0} → {1}";
        internal override string CorrectionMany => "{0} → {1}（{2} か所）";
        internal override string CorrectionNote => "ほかの部分は変更しません。";
        internal override string CorrectionQuestion => "直して変換しますか？";
        internal override string MacroCannotOpen => "マクロ定義ファイルを開けませんでした。";
        internal override string MacroErrorAtLine => "マクロ定義ファイルの {0} 行目に誤りがあります。";
        internal override string MacroCannotRead => "マクロ定義ファイルを読み込めませんでした。";
        internal override string MacroTemplate => """
            % CorrectEqn のマクロ定義ファイルです。
            % \newcommand・\renewcommand・\DeclareMathOperator で定義できます。
            % 保存すると、次の変換から使われます。
            % 例:
            % \newcommand{\R}{\mathbb{R}}
            % \newcommand{\abs}[1]{\left|#1\right|}
            % \DeclareMathOperator{\tr}{tr}

            """;
    }

    private sealed class English : UiStrings
    {
        internal override string NoLabel => "(no label)";
        internal override string AddLabelButton => "Add Label...";
        internal override string AddLabelTitle => "CorrectEqn - Add Label";
        internal override string AddLabelPrompt => "Add a label to equation ({0}).\nLabel:";
        internal override string RenameLabelButton => "Rename Label...";
        internal override string RenameLabelTitle => "CorrectEqn - Rename Label";
        internal override string RenameLabelPrompt => "Rename the label {1} of equation ({0}).\nNew label:";
        internal override string RenameUndoEntry => "Rename Label";
        internal override string RenameWhileTracking => "Labels cannot be renamed while changes are being tracked.";
        internal override string RenameTrackedChanges => "Cannot rename the label {0}: the equation or a reference to it has tracked changes.";
        internal override string RenameOtherFields => "Cannot rename the label {0}: a field that is not a CorrectEqn reference uses the bookmark {1}.";
        internal override string Ok => "OK";
        internal override string Cancel => "Cancel";
        internal override string LabelUndoEntry => "Add Label";
        internal override string EmptyLabel => "Enter a label.";
        internal override string LabelNotReferable => @"This label cannot be referenced with \ref{{…}}: {0}";
        internal override string LabelInComment => "Labels cannot be added to equations in comments.";
        internal override string UpdateLabel => "Check for Updates";
        internal override string UpdateScreenTip => "Checks GitHub for a newer version";
        internal override string UpdateNotInstalled => "This copy of CorrectEqn was not installed with install.cmd, so it cannot update itself.";
        internal override string UpdateCheckFailed => "Could not check for updates.";
        internal override string UpdateUpToDate => "You are using the latest version ({0}).";
        internal override string UpdateAlreadyStaged => "Version {0} has already been downloaded. Restart Word to use it.";
        internal override string UpdateAvailable => "A new version {0} is available (current: {1}).\nUpdate now? It takes effect the next time Word starts.";
        internal override string UpdateFailed => "The update failed. The installed files were not changed.";
        internal override string UpdateAvailableLabel => "Update Available";
        internal override string UpdateAvailableScreenTip => "Version {0} is available. Click to update";
        internal override string UpdateAtStartupLabel => "Check at Startup";
        internal override string UpdateAtStartupScreenTip => "Checks for a newer version when Word starts (at most once every 24 hours)";
        internal override string UpdateSettingFailed => "Could not save the setting.";
        internal override string UpdateStaged => "Version {0} has been downloaded. Restart Word to use it.";
        internal override string HelpLabel => "Help";
        internal override string HelpScreenTip => "Opens the user guide in your browser";
        internal override string HelpFile => "docs/USAGE.md";
        internal override string HelpCannotOpen => "Could not open the user guide in your browser.";
        internal override string ConvertLabel => "LaTeX → Equation";
        internal override string ConvertScreenTip => "Convert the selected LaTeX to a Word equation";
        internal override string PasteLabel => "Paste LaTeX";
        internal override string PasteScreenTip => "Paste the LaTeX on the clipboard as a Word equation";
        internal override string NoClipboardText => "The clipboard holds no text to paste.";
        internal override string ClipboardUnreadable => "Could not read the clipboard. Try again.";
        internal override string PasteInsideEquationOrField => "Cannot paste inside an equation or a field.";
        internal override string PasteDisplayRequiresWholeParagraph => "To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph.";
        internal override string PasteEmpty => "There is no LaTeX to paste.";
        internal override string PasteDisplayWithShapeAnchor => this.DisplayWithShapeAnchor;
        internal override string EditorLabel => "LaTeX Editor";
        internal override string EditorScreenTip => "Open an editor to write LaTeX and insert it as an equation at the cursor";
        internal override string EditorWindowTitle => "LaTeX Editor";
        internal override string EditorInsertButton => "Insert (Ctrl+Enter)";
        internal override string EditorEditTitle => "LaTeX Editor - Edit Equation";
        internal override string EditorReplaceButton => "Replace (Ctrl+Enter)";
        internal override string EditorEmptyReplacement => "Type the LaTeX.";
        internal override string EditorReferencedLabel => "Cannot replace: the label {0} is referenced in the document.";
        internal override string ReplaceKeepsLabelWhileTracking => "Cannot replace while changes are being tracked: the replacement keeps the label {0}.";
        internal override string EditorMultipleEquations => "A paragraph of several equations cannot be edited in the editor.";
        internal override string EditorTrackedEquation => "Equations with tracked changes cannot be edited in the editor.";
        internal override string EditorCommentedEquation => "Equations with comments cannot be edited in the editor.";
        internal override string PasteMultipleEquations => "An equation in a paragraph of several equations cannot be replaced by pasting.";
        internal override string PasteTrackedEquation => "Equations with tracked changes cannot be replaced by pasting.";
        internal override string PasteCommentedEquation => "Equations with comments cannot be replaced by pasting.";
        internal override string EditorNotWritable => "This equation cannot be written as LaTeX ({0}).";
        internal override string EditorMacroNotWritable => "This equation cannot be edited: with the macros redefined in macros.tex, its LaTeX does not give back the original equation. Check the definitions in macros.tex.";
        internal override string EditorEmpty => "Type the LaTeX to insert.";
        internal override string EditorDisplayRequiresWholeParagraph => "To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor.";
        internal override string EditorInsideEquationOrField => "Cannot insert inside an equation or a field.";
        internal override string EditorDisplayWithShapeAnchor => this.DisplayWithShapeAnchor;
        internal override string EditorErrorAt => "Line {0}, character {1}: {2}";
        internal override string EditorApproximationAt => "Line {0}, character {1}: {2} (a replacement is offered when inserting)";
        internal override string EditorCorrectionAt => "Line {0}, character {1}: {2} (a correction is offered when inserting)";
        internal override string EditorAppearanceIgnored => "These items of editor.json were not used: {0}";
        internal override string EditorAppearanceUnreadable => "editor.json could not be read; the default settings are used.";
        internal override string EditorRestoredNotice => "Showing the text this equation was inserted from.";
        internal override string EditorDiscardQuestion => "The text you typed will be lost. Close the editor?";
        internal override string EditorFindWhat => "Find what";
        internal override string EditorReplaceWith => "Replace with";
        internal override string EditorMatchCase => "Match case";
        internal override string EditorTextMode => "Text";
        internal override string EditorStructureMode => "LaTeX structure";
        internal override string EditorFindPrevious => "Find &previous";
        internal override string EditorFindNext => "Find &next";
        internal override string EditorReplaceOne => "&Replace";
        internal override string EditorReplaceAll => "Replace &all";
        internal override string EditorCloseFind => "&Close find";
        internal override string EditorFromStart => "Search continued from the start";
        internal override string EditorFromEnd => "Search continued from the end";
        internal override string EditorNotFound => "Not found";
        internal override string EditorUnsafe => "Not replaced: it would change how the text around it is read";
        internal override string EditorReplaced => "Replaced {0}";
        internal override string EditorSkipped => " ({0} not replaced: they would change how the text around them is read)";
        internal override string EditorNotAnEquation => "The text is not an equation, so it cannot be searched by LaTeX structure";
        internal override string EditorTextUnreadable => "The text cannot be read as LaTeX, so it cannot be searched by structure (line {0}, character {1})";
        internal override string EditorFindUnreadable => "The find text cannot be read as LaTeX (character {0})";
        internal override string EditorReplacementUnreadable => "The replacement cannot be read as LaTeX (character {0})";
        internal override string EditorMenuUndo => "Undo";
        internal override string EditorMenuRedo => "Redo";
        internal override string EditorMenuCut => "Cut";
        internal override string EditorMenuCopy => "Copy";
        internal override string EditorMenuPaste => "Paste";
        internal override string EditorMenuDelete => "Delete";
        internal override string EditorMenuSelectAll => "Select All";
        internal override string MacrosLabel => "Macros";
        internal override string MacrosScreenTip => "Open the file that defines your frequently used commands";
        internal override string LabelsLabel => "Labels";
        internal override string LabelsScreenTip => "Shows the labels of the equation at the cursor, and adds or renames labels";
        internal override string LabelsWindowTitle => "CorrectEqn";
        internal override string NoEquationAtCursor => "No equation was found at the cursor or in the selection.";
        internal override string NoNumberedEquation => "The equations have no numbers. Labels are attached to equation numbers.";
        internal override string CopyEqref => @"Copy \eqref";
        internal override string CopyRef => @"Copy \ref";
        internal override string Close => "Close";
        internal override string UndoEntry => "LaTeX → Equation";
        internal override string SelectionNotPlainText => "Select text only.";
        internal override string NoMathAtCursor => "No equation to convert was found at the cursor.";
        internal override string ReferenceUndefined => "Label not found: {0}";
        internal override string AutomaticNumberOutsideMainText => @"Automatic equation numbers can only be used in the main text. Use \tag{…} for a number, or a starred environment for none.";
        internal override string ConversionInComment => "Conversion is not available in comments.";
        internal override string ConversionUnavailable => "Conversion is not available while a comment is being written, in Read Mode, or in a document whose editing is restricted to filling in forms.";
        internal override string UnstablePageBreak => "This document has a page break that can make Word stop responding. Save the document, close it and open it again, then try again.";
        internal override string InsertionRefused => "Word does not allow inserting here: the place is in a content control that does not accept it, or editing of the document is restricted.";
        internal override string CoveredControlTracked => "A range that covers a whole content control cannot be converted while Track Changes is on. Turn Track Changes off and try again.";
        internal override string DisplayInContentControl => "A display equation cannot be placed in a content control that holds only its paragraph: Word reads it as an inline equation when the document is opened again. Remove the content control, or write the LaTeX as an inline equation.";
        internal override string LabelAlreadyUsed => "Label already used: {0}";
        internal override string DuplicateLabel => "Duplicate label: {0}";
        internal override string LabelTooLong => "Label is too long (maximum 36 encoded characters): {0}";
        internal override string Empty => "No LaTeX is selected.";
        internal override string UnsupportedColor => "Unsupported color specification: {0}";
        internal override string UnsupportedCommand => "Unsupported command: {0}";
        internal override string UnsupportedEnvironment => "Unsupported environment: {0}";
        internal override string UnsupportedCommandSuggestions => "Unsupported command: {0} (did you mean {1}?)";
        internal override string UnsupportedEnvironmentSuggestions => "Unsupported environment: {0} (did you mean {1}?)";
        internal override string SuggestionSeparator => ", ";
        internal override string UnbalancedGroup => "Unbalanced brackets ({ } / \\begin…\\end / \\left…\\right).";
        internal override string MissingArgument => "Missing argument: {0}";
        internal override string UnclosedOptionalArgument => "The optional argument of {0} is not closed with ]. To write a bracket right after {0}, use {{[}}.";
        internal override string UnclosedDelimiter => "The opening delimiter has no matching {0}.";
        internal override string InvalidDelimiter => "This character cannot be used as a delimiter.";
        internal override string DoubleScript => "Double superscript or subscript. Enclose one of them in {}.";
        internal override string MisplacedToken => "This symbol or command is not allowed here.";
        internal override string DisplayEnvironmentNotAlone => @"A display environment (equation, align, gather, multline) must be the whole equation, with no other math before or after it. Write a period or comma inside it, before \end{…}.";
        internal override string RevisionsWithTrackingOff => "The LaTeX has tracked changes, and converting it now would accept them. Turn on Track Changes, or accept or reject the changes first.";
        internal override string RevisionsInOriginalView => "Track Changes is on and the Original view is shown, where the converted equation would not be visible. Switch to a view that shows the changes (for example Simple Markup) and convert again.";
        internal override string RevisionsNotSupported => "The LaTeX has a kind of tracked change that cannot be converted. Accept or reject it first.";
        internal override string DisplayRequiresWholeParagraph => "Select the whole paragraph to convert a display equation.";
        internal override string DisplayWithShapeAnchor => "A display equation cannot be placed in a paragraph that holds a shape's anchor. Anchor the shape to another paragraph first.";
        internal override string MacroExpansionLimit => "Macro expansion does not end (does a macro call itself?).";
        internal override string NestingLimit => "The equation is nested too deeply.";
        internal override string EmptyEquation => "This LaTeX gives an empty equation.";
        internal override string ErrorPositionMarker => "⟨here⟩";
        internal override string UnexpectedError => "An unexpected error occurred during conversion.";
        internal override string ApproximationIntro => "This cannot be converted as written, but it can be with these replacements:";
        internal override string ApproximationRemoved => "(removed)";
        internal override string ApproximationStyleSizeOnly => "(text size only)";
        internal override string ApproximationStyleSizePartly => "(text size change partly applied)";
        internal override string ApproximationStyleNotApplied => "(not applied)";
        internal override string ApproximationOperatorSizeNotApplied => "(operator size not applied)";
        internal override string ApproximationColor => "Color specifications will be lost.";
        internal override string ApproximationQuestion => "Replace and convert?";
        internal override string CorrectionIntro => "This cannot be converted as written, but it can after correcting this name:";
        internal override string CorrectionOne => "{0} → {1}";
        internal override string CorrectionMany => "{0} → {1} ({2} places)";
        internal override string CorrectionNote => "Nothing else is changed.";
        internal override string CorrectionQuestion => "Correct it and convert?";
        internal override string MacroCannotOpen => "The macro file could not be opened.";
        internal override string MacroErrorAtLine => "There is an error in line {0} of the macro file.";
        internal override string MacroCannotRead => "The macro file could not be read.";
        internal override string MacroTemplate => """
            % CorrectEqn macro definitions.
            % Define commands with \newcommand, \renewcommand or \DeclareMathOperator.
            % Saved definitions are used from the next conversion.
            % Examples:
            % \newcommand{\R}{\mathbb{R}}
            % \newcommand{\abs}[1]{\left|#1\right|}
            % \DeclareMathOperator{\tr}{tr}

            """;
    }
}
