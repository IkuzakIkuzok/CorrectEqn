# CorrectEqn

[English](README.md)

LaTeX の数式を Word の数式に変換する Word アドインです。

![Word に LaTeX を入力して選択し、LaTeX → Equation を押すと Word の数式に変わる様子](docs/images/demo.gif)

リボンのボタン、ダイアログ、エラーメッセージ、**ヘルプ**で開くページは、Office の表示言語が日本語の場合は日本語に、それ以外の場合は英語になります。

文書中の LaTeX を選択して **挿入タブ → LaTeX → 「LaTeX → 数式」** を押すと、選択範囲が Word の数式（OMML）に置き換わります。
変換結果は普通の Word の数式なので、文書は CorrectEqn に依存しません。アドインを入れていない人も、Word の数式エディターでそのまま編集できます。

## 使い方

本文、脚注、文末脚注、テキストボックス、ヘッダー、フッターで変換できます。コメント内、閲覧モード、および編集の制限で「フォームへの入力」が設定された文書では変換できません。
自動の式番号は本文でのみ使えます。それ以外では `\tag{…}` を使ってください。

1. 文書に LaTeX を書きます（例: `$\frac{a}{b}$`、`\begin{align} x &= 1 \end{align}`）。
2. その部分を選択します。
3. 挿入タブの「LaTeX → 数式」を押します。

何も選択していない場合は、カーソルが数式の内側または直後にあれば、その数式（`$…$`、`$$…$$`、`\(…\)`、`\[…\]`）を変換します。

別の場所で書いた LaTeX は、コピーしてから **挿入 → LaTeX → LaTeX を貼り付け** を押すと、クリップボードの LaTeX を数式に変換してカーソル位置に挿入します（文字列を選択している場合は、選択範囲と置き換えます）。クリップボードの内容は書式なしのテキストとして読み取り、変更しません。選択して変換できるもの（`\ref{…}` / `\eqref{…}` を含む）はすべて、変換できる場所であれば貼り付けられます。インライン数式と別行立て数式の規則も変換と同じで（下記）、別行立て数式は空の段落にカーソルを置くか、段落全体を選択して貼り付けます。数式やフィールドの中には貼り付けられません。1 回の貼り付けは元に戻す操作 1 回分で、変更履歴の記録がオンのときは数式が挿入として記録されます。

波括弧の入力を補助するエディタで LaTeX を書くこともできます。**挿入 → LaTeX → LaTeX エディタ** を押し、LaTeX を書いて **Ctrl+Enter**（または **挿入**）を押すと、「LaTeX を貼り付け」と同じ規則と確認で、カーソル位置に（文字列を選択している場合は選択範囲と置き換えて）挿入します。挿入できない場合は、書いた内容を残したままエディタが開いています。`{` を入力すると閉じる `}` も入ります（文字列を選択している場合はそれを囲みます）。ただし `\{` のようにエスケープした `{` では、`{` だけが入ります。`}` の直前で `}` を入力するとその `}` の後ろへ移動し、`{` と `}` の間で Backspace を押すと両方を消します。`\begin{…}` を閉じる `}` を入力すると、対応する `\end{…}` もカーソルの後ろに入ります（その `\end` がすでにある場合は入りません）。**Tab** でカーソル位置に空白を 2 つ入れ（文字列を選択している場合は選択した各行を空白 2 つ分字下げし）、**Shift+Tab** で 1 段戻します。**Enter** は現在の行の字下げを引き継ぎます。`\begin{…}` と対応する `\end{…}` の間で押すと、`\end{…}` を次の行に移し、間に字下げした行を入れます。ボタンへは **Ctrl+Tab** で移動します。数式の中にカーソルを置いて（または数式を選択して）**LaTeX エディタ** を押すと、その数式を LaTeX に戻した状態でエディタが開き、**Ctrl+Enter**（**置き換え**）で置き換えます。環境は 1 行に 1 行ずつ、空白 2 つで字下げして書き出します。式番号、`\tag`、`\label` も LaTeX に戻り、置き換えても残したラベルへの参照はそのまま使えます。文書中で参照されているラベルは、置き換えでなくすことはできません。変更履歴のある数式、LaTeX に戻せない部分を含む数式は、この方法では編集できません。入力中は、テキストの下の行に最初の変換エラーとその位置（行と文字）が表示されます。未定義のラベルなど文書に関わる確認は、挿入するときに行います。**Esc** を押すと、挿入せずに閉じます。空白以外の文字が入力されている場合は閉じる前に確認し、**いいえ** を選ぶと入力に戻ります。

変換後、カーソルはインライン数式や参照の直後、または別行立て数式の次の段落の先頭に移動します。次の段落がない場合は、空の段落を追加します。

1 回の変換は、元に戻す操作 1 回分です（Word の「元に戻す」の履歴には「LaTeX → 数式」と表示されます）。
エラーの場合は、理由と、LaTeX の中で問題が見つかった箇所（`⟨ここ⟩` の印）がメッセージに表示され、文書は変更されません。

変更履歴の記録がオンのときは、変換も変更履歴として記録されます（数式は挿入、LaTeX は削除）。すでに変更履歴のある
LaTeX は、段落記号の挿入や削除も含めて、どの表示でも、すべての変更を承諾した後の内容として変換されます。後から変換
だけを元に戻しても、それまでの変更履歴はそのまま残ります。ただし、変換の直前に自分で行った削除は、変換による削除と
まとめられ、一緒に元に戻ることがあります。

変更履歴の記録がオフのときは、変換すると変更を承諾したことになるため、変更履歴のある LaTeX は変換しません。
変更履歴の記録がオンのときは、「初版」の表示では変換しません（変換した数式が表示されないため）。

**挿入 → LaTeX → ヘルプ**を押すと、インストールしているバージョンのこのページがブラウザーで開きます。

### インライン数式と別行立て数式

| 選択した内容 | 変換結果 |
|---|---|
| `$…$`、`\(…\)` | インライン数式 |
| `$$…$$`、`\[…\]` | 別行立て数式 |
| `\begin{equation}…\end{equation}`（`equation*`、`align`、`align*`、`gather`、`gather*` も同様） | 別行立て数式 |
| 区切り記号なしで、段落全体を選択 | 別行立て数式 |
| 区切り記号なしで、段落の一部を選択 | インライン数式 |

貼り付けでは、空の段落に置いたカーソルは段落全体の選択と同じに扱います。

ほかの数式のすぐ前後に、間に何もない状態でインライン数式を変換または貼り付けると、Word が二つを一つの数式にまとめます。後から間の文字を削除した場合も、Word は二つの数式をまとめます。別々にしておきたい数式の間には、空白などの文字を入れてください。

別行立て数式は 1 つの段落を占めるので、段落全体（式が複数の段落にわたる場合はそれらの段落全体）を選択して変換してください。
段落のスタイルと書式はそのまま残ります。

### 式番号

- `equation`、`align`、`gather` の各行には自動で番号が付きます。`\notag` / `\nonumber` を書いた行には付きません。
  `*` 付きの環境には付きません。
- `\tag{X}` は `(X)`、`\tag*{X}` は `X` になります。どちらも別行立て数式ならどこでも使えます。
- 番号は、Word で番号を付けた数式と同じく右端に置かれます。
- 自動の番号は Word の `SEQ Equation` フィールドで、自動番号のある数式を変換するたびに、文書の順に振り直されます。
  数式を手で移動・削除したあとは、全体を選択して F9 でフィールドを更新してください。

### 参照

番号のある数式行に `\label{eq:energy}` を付け、数式の外に書いた `\ref{eq:energy}` または
`\eqref{eq:energy}` を選択するか、その中にカーソルを置いて変換ボタンを押します。
それぞれ `1`、`(1)` を表示する Word の REF フィールドになります。参照は、数式を変換できる場所ならどこでも変換できます。参照先の数式を先に変換してください。
未定義のラベルへの参照や、文書内で既に使われているラベルの重複定義はエラーになり、文書は変更されません。
インライン数式や番号のない行のラベルは無視します。空のラベルはエラーです。数式内の参照には対応していません。

変換済みの数式にカーソルを置くか、複数の数式を選択し、**挿入 → LaTeX → ラベル**を押すと、
番号の付いた各行と元のラベルを `(2)  eq:energy` のように文書順で表示します。
ラベルのない行は `(2)  (ラベルなし)` と表示します。その行を選んで **ラベルを付ける...**
（Enter またはダブルクリックも可）を押すと、`\label` と同じ規則でラベルを追加できます。追加したラベルは、元に戻す操作 1 回で取り消せます。
ラベルの付いた行を選んで **\eqref をコピー**（Enter またはダブルクリックも可）か **\ref をコピー**を押すと、
参照をコピーしてウィンドウを閉じます。**閉じる**や Esc ではコピーしません。
文書を変更するのは **ラベルを付ける...** だけです。どの操作でも Word の選択範囲は変わりません。
番号が括弧で囲まれている場合は、`\tag{…}` と同様に括弧を除いた部分を参照先にします。
そのため、`\tag*{(A)}` で変換した数式に追加したラベルの `\ref` は `A` と表示されます。

ラベルの大文字・小文字や空白はそのまま保持されます。ブックマーク名には予約済みの接頭辞 `CEq_` と、
可逆な ASCII 符号化を使います。英小文字と数字はそのまま、`: - . _` は `_c _h _d _u`、
英大文字は `_k` と小文字、その他は UTF-16 コード単位ごとに `_x` と16進数4桁になります。
符号化した部分が **36 文字**を超えるラベルはエラーになります。例えば `eq:energy` は `CEq_eq_cenergy` になります。
この名前は Word の「ブックマーク」「相互参照」ダイアログに表示されます。
自分で作るブックマークには `CEq_` で始まる名前を使わないでください。

自動番号のある数式を挿入すると、本文中の CorrectEqn の式番号を更新してから、文書内のすべての参照
（本文・脚注・文末脚注・コメント・テキストボックス・ヘッダー・フッター）を更新します。式番号フィールドは本文にのみあります。更新するのは CorrectEqn が書く形式に完全一致するフィールドだけです。
数式外の図表番号やその他のフィールドは更新しません。参照は保存して開き直した後も保持されます。

## 対応している LaTeX

トークン間の空白は無視され、`%` から行末まではコメントです。記号は `unicode-math` パッケージと同じ文字に変換されます。
そのほかの文字（`α`、`→`、日本語など）はそのまま使われます。

| 分類 | 対応しているもの |
|---|---|
| 文字・数字・記号 | `+ - = < > ( ) [ ] , . ; : ! / ' ''` と縦棒（`-` はマイナス記号、`'` はプライムになります） |
| ギリシャ文字 | `\alpha` … `\omega`、`\varepsilon \vartheta \varpi \varrho \varsigma \varphi`、`\Gamma \Delta \Theta \Lambda \Xi \Pi \Sigma \Upsilon \Phi \Psi \Omega`（立体）、`\varGamma \varDelta \varTheta \varLambda \varXi \varPi \varSigma \varUpsilon \varPhi \varPsi \varOmega`（斜体） |
| 二項演算子 | `\pm \mp \times \div \cdot \ast \circ \bullet \oplus \ominus \otimes \cap \cup \wedge \land \vee \lor \neg \lnot \setminus`、`\amalg \bigtriangledown \bigtriangleup \dagger \ddagger \odot \oslash \sqcap \sqcup \star \triangleleft \triangleright \uplus \wr \diamond \bigcirc` |
| 関係記号 | `\leq \le \geq \ge \neq \ne \approx \equiv \sim \simeq \cong \propto \ll \gg \subset \subseteq \supset \supseteq \in \notin \ni \perp \parallel \mid`、`\asymp \bowtie \dashv \doteq \frown \smile \models \prec \preceq \succ \succeq \sqsubseteq \sqsupseteq \vdash \owns` |
| 矢印 | `\xrightarrow[…]{…} \xleftarrow[…]{…}`（上下両方にラベルがある場合、Word 上で後から下側のラベルを編集しても矢印の幅は変わりません）、`\to \rightarrow \leftarrow \gets \Rightarrow \Leftarrow \Leftrightarrow \leftrightarrow \longrightarrow \longleftarrow \Longrightarrow \Longleftrightarrow \mapsto \implies \iff \uparrow \downarrow`、`\hookleftarrow \hookrightarrow \leftharpoondown \leftharpoonup \rightharpoondown \rightharpoonup \Longleftarrow \longleftrightarrow \longmapsto \nearrow \nwarrow \searrow \swarrow \Uparrow \Downarrow \updownarrow \Updownarrow \impliedby` |
| その他の記号 | `\infty \partial \nabla \forall \exists \emptyset \varnothing \hbar \ell \Re \Im \aleph \angle \prime \dots \ldots \cdots \vdots \ddots`、`\clubsuit \diamondsuit \heartsuit \spadesuit \flat \natural \sharp \wp \surd \triangle \imath \jmath \mathdollar \mathparagraph \mathsection \mathsterling \mathellipsis \cdotp \colon \dotsb \dotsi \dotsm \dotsc \dotso` |
| AMS symbols | `amssymb` の全記号（「対応していないもの」に挙げたものを除く） |
| エスケープした文字 | `\{ \} \# \% \& \_ \$`、バックスラッシュ + 縦棒（= `\Vert`） |
| 空白 | `\, \: \; \! \quad \qquad ~ \thinspace \medspace \thickspace \negthinspace \negmedspace \negthickspace \nobreakspace \enspace`、バックスラッシュ + スペース |
| 分数 | `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom` |
| 根号 | `\sqrt{x}`、`\sqrt[n]{x}` |
| 囲み | `\boxed{…}` |
| 打ち消し線 | `\cancel{…} \bcancel{…} \xcancel{…}` |
| 否定 | `\not` は否定形の文字が存在する場合のみ対応（例: `\not=` `\not\in` `\not\subseteq`）。`\not\leqslant` などは Word が斜線を重ねて表示できないためエラーになります。 |
| 上付き・下付き | `x^a`、`x_a`、`x_a^b`、土台のない添字（`{}^{14}C`）、`\prescript{上付き}{下付き}{本体}` |
| 大型演算子 | `\sum \prod \coprod \int \iint \iiint \oint \bigcup \bigcap \bigoplus \bigotimes`（上下限、`\limits` / `\nolimits` 付きも可）、`\bigodot \bigsqcup \biguplus \bigvee \bigwedge \iiiint`、四隅の添字 `\sideset{_a^b}{_c^d}\sum` |
| 関数 | `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \log \ln \lg \exp \dim \ker \deg \arg \hom`、`\operatorname{…}` |
| 極限型の関数 | `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd`、`\operatorname*{…}`（上下限は、ディスプレイスタイルでは名前の下と上に、それ以外では横に置かれます。`\limits` / `\nolimits` を付けるとそれに従います） |
| 括弧 | `\left … \middle … \right`（中身に合わせて伸びる）、`\big \Big \bigg \Bigg` とその `l` / `r` / `m` 付き（大きさは反映されず、通常の大きさの括弧になります）；`\ab(…)`（physics2；`[ ] \{ \} < > \lbrace \langle \vert \Vert`、縦棒、バックスラッシュ + 縦棒にも対応；`\ab*`、`\ab\big` … `\ab\Biggg`）、`\pab \bab \Bab \vab \aab \Vab` |
| 括弧に使える文字 | `( ) [ ] / . \{ \} \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert`、縦棒、バックスラッシュ + 縦棒、`\lbrace \rbrace \backslash` |
| アクセント | `\hat \widehat \bar \tilde \widetilde \vec \dot \ddot \acute \grave \breve \check`、`\mathring \dddot \ddddot` |
| 上下に置くもの | `\overline \underline \overbracket \underbracket \overparen \underparen \overbrace{…}^{…} \underbrace{…}_{…} \overset \stackrel \underset \overrightarrow \overleftarrow \overleftrightarrow \underrightarrow \underleftarrow \underleftrightarrow` |
| 剰余 | `\bmod \pmod{n} \mod{n} \pod{n}` |
| 見えない数式・寸法の調整 | `\phantom \hphantom \vphantom \smash \mathrlap` |
| 数式のグループ | `\ensuremath{…}` |
| 色 | `\color{spec}`、`\textcolor{spec}{x}`。xcolor の基本色名: red, green, blue, brown, lime, orange, pink, purple, teal, violet, cyan, magenta, yellow, olive, black, darkgray, gray, lightgray, white。`[model]{values}` による `rgb`、`RGB`、`HTML`、`gray` モデル |
| 書体 | `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak \boldsymbol \bm \mathnormal` |
| テキスト | `\text{…} \textrm{…} \mbox{…} \textbf{…} \textit{…}`（空白も保持） |
| 行列 | `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix smallmatrix array`（`array` は `l c r`、`*{n}{…}`、`[t]`/`[b]`/`[c]`、両端の `@{}`） |
| 場合分け | `cases`（列は左揃え、括弧は伸びる） |
| 複数行 | `align align* gather gather* equation equation*`（別行立てのみ）、`aligned gathered split`（どこでも）。`&` で LaTeX と同じように位置を揃えます。 |
| 式番号 | `\tag{…} \tag*{…} \notag \nonumber \label{…}` |
| 数式スタイル | `\displaystyle \textstyle \scriptstyle \scriptscriptstyle` |

書体コマンドの入れ子は LaTeX に従い、内側の指定が優先されます。`\boldsymbol` / `\bm` は太字を追加します。
`\mathit` 内の数字は立体のままで、`\mathnormal` の数字はオールドスタイルにはなりません。Word に該当する数字がないためです。

`\!`、`\negthinspace`、`\negmedspace`、`\negthickspace` は、Word の数式に負の空白がないため無視されます。

ディスプレイスタイルまたはテキストスタイルの `,` と `;` の後には、同じグループ・セル・数式の中で別の数式要素が続く場合に細い空白が入ります（続く数式要素を探すときは、空白コマンド、`\label`、`\color`、`\tag`、スタイル切り替えを飛ばします）。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。グループ・セル・数式・`\left…\right` の区間・大型演算子の被演算子の末尾にも入れません。`1{,}5` のように空白を入れたくないときは、`{,}` や `{;}` と書いてください。それ以外の数式要素間の空白は、次の2つの段落で説明するものを除いて Word に任せます。

Word では一部の記号の空白が LaTeX と異なるため、アドインで補正します。`:` は LaTeX と同じく関係記号として空白が入り（`f : A \to B`、`x := y`。`\colon` は句読点のコロンのまま）、`!` と `\triangle` は通常の記号として、`\xrightarrow` と `\xleftarrow` は関係記号として空白が入ります。このため、`:`、`!`、`\triangle`、`:` や `\xrightarrow`、`\xleftarrow` に隣接する関係記号（`x := y` など）、それらの直前・直後の符号（`x := -1` など）はボックス（`m:box`）に入り、`:` と矢印の前後の空白は空白文字として挿入されます。Word 上で見えるので削除もできます。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。

`\iff`、`\implies`、`\impliedby` には、amsmath と同じく矢印の前後に `\;` と同じ空白が入ります。`align`、`align*`、`aligned` では、列の組（`a &= b & c &= d`）の間に `\quad` と同じ空白が入ります。`align` と `align*` では、LaTeX は組を行全体に広げますが、Word では `\quad` 分の間隔になります。式番号の付いた行では、Word も組を行全体に広げます。

`\sin` や `\lim` などの関数名の直後に書いた括弧・文字・数字は、LaTeX と同じ間隔で表示されます。たとえば `\sin(-x)`、`\lim_{x\to0} f(x)`、`\sin 2x` に余分な隙間は入りません。Word ではこれらが関数の引数になりますが、間隔を合わせるためのもので、関数が何に作用するかを表すものではありません。`\sin x, y` では、カンマの前に Word によって小さな隙間が入ります。

`\sfrac` と `\nicefrac` は斜めの分数になります。

`\smash{x}`（または `[tb]`）はベースラインより上の高さと下の深さを、`[t]` は上側だけ、`[b]` は下側だけをゼロにします。`\mathrlap{x}` は内容を表示したまま幅をゼロにします。

`\overbracket`・`\underbracket`・`\overparen`・`\underparen` にも、`\overbrace`・`\underbrace` と同様に、上に置く括弧には `^`、下に置く括弧には `_` で注釈を付けられます。

`\prescript{上付き}{下付き}{本体}` は本体の前に添字を置きます。空の添字や、コマンドの後に通常の添字を付ける形にも対応します。

`\sideset{_a^b}{_c^d}\sum` は大型演算子の四隅に添字を置きます（`{'}` のようなプライムも使えます）。`\sideset` の演算子の後に書いた上下限は、ディスプレイスタイルでは上下に、それ以外では横に置かれます（`\limits` / `\nolimits` があればそれに従います）。`\sideset` はディスプレイスタイル以外では近似変換が必要です（「近似変換」の節を参照）。

`aligned` と `gathered` では `\begin{…}` の後に `[t]`、`[b]`、`[c]` を指定できます。
それぞれ先頭行、最終行、中央を周囲の数式に揃えます。省略時は `[c]` と同じです。
オプションの前には空白やコメントを置けます。それ以外の値は通常・近似どちらの変換でもエラーになります。
`\\` で改行できる場所では `\\*` も近似なしで使用できます。Word は数式配列をページ間で分割しません。
改行の行間オプションは空白やコメントの後でも認識されます。次の行を文字としての角括弧で始めるには `\\ {[}…` と書いてください。

`\displaystyle`、`\textstyle`、`\scriptstyle`、`\scriptscriptstyle` は、グループ・引数・行列のセル・`&` で区切られた位置合わせの各部分の末尾まで適用されます。入れ子の指定を含め、文字の大きさの変化を反映します。現在と同じスタイルの指定はそのまま変換できます。

次の場合は Word で再現できないため、通常の変換ではエラーになります（分数については、別行立て数式での例外を後述します）。

- 指定の範囲に分数がある
- ディスプレイスタイルとほかのスタイルを切り替える範囲に大型演算子がある（ただし、分数の分子・分母、上付き・下付きの添字（上下限、`\underset`・`\overset`、矢印のラベルを含む）、根号の指数の中の大型演算子は、それぞれのスタイルになるので数えません。`\textstyle` の後では、`\boxed` の中や `aligned`・`gathered`・`split` の中の大型演算子も数えません）
- 文字の大きさを変える範囲に `\boxed` や行列などの環境がある
- スクリプトスクリプトスタイルから 2 段階大きくする

近似変換では反映できる範囲で文字の大きさを変え、「文字の大きさだけ反映」「文字の大きさの変化を一部だけ反映」「反映されません」のいずれかを、コマンドと種類ごとに一度ずつ確認画面に表示します。

`\dfrac` / `\dbinom` / `\cfrac` は分数全体をディスプレイスタイル、`\tfrac` / `\tbinom` はテキストスタイルにします。`\cfrac` の分子と分母は、amsmath に合わせて `\dfrac` と同じテキストスタイルになります。現在と同じスタイルならそのまま変換でき、それ以外は同じ近似方針に従います。別行立て数式の中では、スクリプトスタイル・スクリプトスクリプトスタイルの部分を除き、Word は分数の中や行列のセルの中にある分数も元の大きさで描きます。この範囲では `\dfrac`・`\dbinom`・`\cfrac`（たとえば連分数 `\cfrac{1}{1+\cfrac{1}{x}}`）もそのまま変換でき、`\displaystyle` も、指定の範囲に大型演算子がなければそのまま変換できます。この範囲のテキストスタイルの分数（`\frac{1}{1+\frac{1}{x}}` の内側の分数、行列のセルの分数、`\tfrac` など）は、LaTeX と同じく分子と分母をスクリプトスタイルの大きさにします。この範囲で分数の前に置いた `\textstyle` も、指定の範囲に大型演算子がなければそのまま変換できます。`smallmatrix` はセルをスクリプトスタイルにし、行と列の間隔には Word の行列の既定値を使います。スクリプトスクリプトスタイル内では近似変換が必要で、小さいままになります。セル内の分数やディスプレイスタイルの大型演算子も近似変換が必要になる場合があります。

`array` は `l c r` の列指定、入れ子を含む `*{n}{…}` の繰り返し（最大 255 列）、縦位置 `[t]`/`[b]`/`[c]` に対応します。列間は 1em、両端は 0.5em で、両端の `@{}` はその余白を取り除きます。縦罫線、行頭の `\hline` と `\cline`、列間の `@{}` は通常の変換ではエラーになり、近似変換では削除されます。その他の列型と `@{text}` には対応していません。

`\mathrlap[style]{x}` のオプションには上記 4 個のスタイルコマンドのいずれか（前後の空白可）、または空の指定を使えます。それ以外のオプションは通常の変換ではエラー、近似変換では削除されます。`\mathllap` と `\mathclap` は近似変換が必要で、文字を重ねて表示する効果は失われますが、オプションのスタイル指定は反映されます。

`\cfrac` の配置オプションには対応しません。

## マクロ

**挿入 → LaTeX → マクロ定義** を押すと、`%APPDATA%\CorrectEqn\macros.tex` がメモ帳で開きます。
ファイルがなければ、コメント付きの例を含む UTF-8 ファイルを作成します。保存した定義は次の変換から反映され、
Word の再起動は不要です。ファイルがない場合や空の場合は通常どおり変換します。定義はすべての文書で使えます。
変換後の数式には展開結果が入るため、文書は定義ファイルに依存しません。

```latex
\newcommand{\R}{\mathbb{R}}
\newcommand\abs[1]{\left|#1\right|}
\DeclareMathOperator{\tr}{tr}
```

ファイルには空白、`%` コメント、`\newcommand`、`\renewcommand`、`\DeclareMathOperator` を書けます（`*` 付きの演算子は `\lim` と同様に、ディスプレイスタイルでは上下限を下と上に、それ以外では横に置きます）。
名前には半角英字を使い、大文字と小文字は区別します。`\newcommand` と `\renewcommand` はマクロ名を囲む波括弧を省略できます。
`*` 付きの形も書けますが、`*` の有無で動作は変わりません。引数の個数は 0～9 個で、1 個以上の場合は `[1]`～`[9]` で指定し、定義の中では `#1`～`#9` で参照します。
既存のマクロや組み込みコマンドを置き換えるには `\renewcommand` を使います。`\newcommand` で既知の名前は定義できません。
引数は波括弧で囲んだグループまたは単一トークンです。テキストやタグの中も含めて入れ子のマクロを展開し、
1 回の変換で 1000 回を超える展開はエラーになります。

LaTeX と同様に、`[n][default]` で n 個の引数のうち最初の引数を省略可能にできます。
たとえば `\newcommand{\name}[2][D]{(#1|#2)}` に対して、`\name[value]{x}` は最初の引数を指定し、
`\name{x}` は既定値を使います。このようなマクロの直後の `[` は常に省略可能な引数の開始になります。
角括弧そのものを書くには `{[}` と書いてください。

定義ファイルに誤りがあると、直すまで変換できません。エラーメッセージに行番号と誤りの場所が表示されます。

選択範囲内の `\newcommand` などの定義には対応していません。定義ファイルでも `\def`、`\let`、
`\newenvironment` は使えません。

## 近似変換

通常の変換に失敗すると、以下の規則に従って近似変換を試みます。成功した場合だけ、近似した内容の一覧を示す「はい／いいえ」の確認画面が出ます。「はい」を選ぶと数式が挿入されます。通常の変換と同様に、元に戻す操作 1 回で取り消せます。「いいえ」を選ぶと元のエラーを表示します。近似変換も失敗した場合は、近似変換のエラーを表示します。ユーザー定義のマクロは置き換えより優先され、マクロの展開結果にも置き換えが適用されます。未対応の色指定は削除され、確認画面にも表示されます。下の一覧にあるコマンドのうち、引数を取るものについては、省略可能な引数や `*` 付きの形には対応しません。ただし `\mathllap` と `\mathclap` は例外です。省略可能な引数によるスタイル指定は反映されますが、文字を重ねて表示する効果は失われます。

`\sfrac[instance]{a}[separator]{b}`、`\nicefrac[font]{a}{b}`、`\overbracket[thickness][height]{x}`、`\underbracket[thickness][height]{x}` のオプションは通常の変換ではエラーになります。近似変換ではオプションを削除し、該当するコマンドをそれぞれ一度ずつ一覧に表示します。無効な `\smash` オプションはどちらの変換でもエラーになります。

行間指定 `\\[length]` と `\\*[length]` は通常の変換ではエラーになります。近似変換では行間指定を削除し、
複数行に指定があっても `\\[…]` → `\\` を一度だけ一覧に表示します。Word の行間指定は個々の行ではなく配列全体に適用されるためです。
閉じる `]` がないオプションは、どちらの変換でもエラーになります。

`array` の縦罫線、`\hline`、`\cline`、列間の `@{}` は通常の変換ではエラーになります。近似変換ではこれらを削除し、種類ごとに一度ずつ、最初に現れた順に一覧に表示します。

`multline` と `multline*` は通常の変換ではエラーになります。近似変換では各行を `gather` の行として、すべて中央にそろえます（LaTeX では最初の行が左寄せ、最後の行が右寄せになります）。一覧には `\begin{multline}` → `\begin{gather}`（星付きは `\begin{multline*}` → `\begin{gather*}`）を一度だけ表示します。`multline` の式番号は 1 つで、最後の行に付きます。`\tag`・`\label`・`\notag` はどの行に書いてもかまいません。`\tag` と `\label` はそれぞれ 1 回までです。

`\sideset` は amsmath と同じく演算子をディスプレイの大きさで描きます。Word で再現できない位置（インライン数式、テキストスタイルの分数、添字の中）では通常の変換はエラーになります。近似変換では Word の演算子の大きさのまま変換し、`\sideset` を「（演算子の大きさの指定は反映されません）」として一覧に表示します。

- `\shortmid` → `\mid`; `\shortparallel` → `\parallel`; `\nshortmid` → `\nmid`; `\nshortparallel` → `\nparallel`; `\thicksim` → `\sim`; `\thickapprox` → `\approx`; `\smallsmile` → `\smile`; `\smallfrown` → `\frown`; `\smallsetminus` → `\setminus`; `\varpropto` → `\propto`
- `\varsubsetneq` → `\subsetneq`; `\varsupsetneq` → `\supsetneq`; `\varsubsetneqq` → `\subsetneqq`; `\varsupsetneqq` → `\supsetneqq`; `\lvertneqq` → `\lneqq`; `\gvertneqq` → `\gneqq`; `\lhd` → `\vartriangleleft`; `\rhd` → `\vartriangleright`; `\unlhd` → `\trianglelefteq`; `\unrhd` → `\trianglerighteq`
- `\arrowvert` → `\vert`; `\Arrowvert` → `\Vert`; `\bracevert` → `\vert`; `\lgroup` → `(`; `\rgroup` → `)`; `\ldotp` → `.`; `\smallint` → `\int`; `\idotsint` → `\int\cdots\int`; `\varlimsup` → `\limsup`; `\varliminf` → `\liminf`
- `\pmb{x}` → `\boldsymbol{x}`; `\mathpunct{x}` → `x\,`; `\mathord{x}` → `x`; `\mathopen{x}` → `x`; `\mathclose{x}` → `x`; `\mathclap{x}` → `x`; `\mathllap{x}` → `x`; `\vspace{…}` → 削除; `\hfill` → 削除

## 対応していないもの

以下のうち特に断りのないものは、「対応していないコマンドです」または「対応していない環境です」というエラーになります。

- **環境**: `multline`（近似変換で変換できます）、`eqnarray`、および上の表にない環境
- **`array` の機能**: `\multicolumn`、列指定の `@{text}`、`!{…}`、`>{…}`、`<{…}`、列型 `p{…}`、`m{…}`、`b{…}`、`w{…}{…}`。どちらの変換でもエラーになります。
- **コマンド**: `\mathop`、および上の表にないコマンド。`\ref` と `\eqref` は数式の外でのみ使え（「参照」の節を参照）、数式の中では使えません。
  `\limits` / `\nolimits` を大型演算子・極限型の関数以外の後ろに書くと、「この位置には書けない記号・コマンドです」というエラーになります。
- **未対応の AMS 記号と `latexsym` パッケージの記号名**: `\varpropto \smallsmile \smallfrown \shortmid \shortparallel \nshortmid \nshortparallel \thicksim \thickapprox \varsubsetneq \varsupsetneq \varsubsetneqq \varsupsetneqq \lvertneqq \gvertneqq \smallsetminus \nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq \lhd \unlhd \rhd \unrhd`。次の 8 個の否定形を除き、近似変換で置き換えを提案します。
  8 個の否定形 `\nleqslant \ngeqslant \npreceq \nsucceq \nleqq \ngeqq \nsubseteqq \nsupseteqq` には U+0338 COMBINING LONG SOLIDUS OVERLAY が必要ですが、Word はこれを重ねずに別の斜線として表示します。
- **その他の未対応記号**: `\arrowvert` `\Arrowvert` `\bracevert`（固有の文字なし）、`\lgroup` `\rgroup` `\lmoustache` `\rmoustache`（Word で伸びない）、`\ldotp`（文字としては通常のピリオドと同じ）、`\smallint`（小さい積分記号で、固有の文字がない）、`\idotsint`（1 文字の記号がない）。`\lmoustache` と `\rmoustache` を除き、近似変換で置き換えを提案します。
- **色**: 色の式（例: `red!50`）、上記以外のモデル、dvipsnames / svgnames などの色名セットには未対応です。未対応の色指定は近似変換で削除されます。`\definecolor`、`\colorbox` / `\fcolorbox` には未対応です。`\left … \right` の括弧（`\middle` を含む）は、すべて `\left` の位置の色になります。LaTeX では各括弧の位置で色を変えられますが、Word では括弧構造全体に一つの色しか指定できません。
- **フォント**: `\textsf` / `\texttt` は、使用するフォントが文書ごとの選択になるため対応しません。
- **スクリプト書体**: `\mathscr` は未対応です。Word が `\mathcal` と `\mathscr` を同じ字形で表示するためです。
- **パッケージ**: `siunitx`、化学式のパッケージ（`mhchem` など）、`physics`、physics2 の `ab` 以外のモジュール（physics2 の `ab` コマンドのみ対応）
- **括弧の大きさ**: `\big` … `\Bigg` は通常の大きさの括弧になります（伸びる括弧には `\left … \right` を使ってください）。
- **深すぎる入れ子**: 入れ子が深すぎる数式は「数式の入れ子が深すぎます。」というエラーになります。Word が受け付ける入れ子は、分数・添字・大型演算子・`\left … \right`・関数でおよそ 120 段、行列でおよそ 80 段までです。このほか、読み取る入れ子は 255 段までです。数式の要素（文字、記号、コマンド、波かっこのグループ、`\left … \right`、環境）はそれぞれ 1 段と数え、コマンドの引数や、グループ・`\left … \right`・環境の中にある要素は、それより 1 段深くなります（`{x}` の `x` は 2 段目、`\frac{x}{y}` の `x` は 3 段目です）。
- **1 つの選択範囲に複数の式**: `$a$ と $b$` のような選択は 2 つの式に分かれません。1 つずつ変換してください。
- **文字以外を含む選択**: 数式、フィールド、図形を含む範囲は変換できません。
  表のセル内の数式は変換できますが、セルをまたぐ範囲や表を含む範囲は変換できません。
  テキストボックスなど浮動図形のアンカーがある段落では、別行立て数式に変換できません（Word がその段落では別行立て数式を表示できないため）。図形を別の段落に固定してから変換してください。
- **文書全体の一括変換**: 文書中の `$…$` をまとめて探して変換する機能はありません。
- **逆変換**: Word の数式から LaTeX への変換はできません。元の LaTeX は文書に残らないので、必要なら別に保存しておいてください。

## 動作環境

- Windows、Word 2013 以降（デスクトップ版、32 ビット / 64 ビット）
- .NET Framework 4.7.2 と Visual Studio 2010 Tools for Office Runtime（VSTO ランタイム）

## インストール

1. [Releases](https://github.com/IkuzakIkuzok/CorrectEqn/releases) のページから `CorrectEqn-<バージョン>.zip` をダウンロードします。
2. zip ファイルをすべて展開します（展開先はどこでも構いません）。
3. 展開したフォルダーの `install.cmd` を実行します。「発行元を確認できません」と表示されたら **インストール** を選びます。
4. Word を起動していた場合は再起動します。挿入タブに「LaTeX → 数式」ボタンが表示されます。

.NET Framework 4.7.2 または VSTO ランタイムが入っていない場合だけ、`setup.exe` が先にそれらをインストールするため管理者権限が必要です。
インストーラーのメッセージは英語です。インストール用のファイルは `%LOCALAPPDATA%\CorrectEqn` に置かれます。

**インストールに失敗する場合**: 「証明書が信頼されていないか、アプリケーションが信頼された場所にありません」と表示されたときは、
zip を右クリック →「プロパティ」→「全般」タブの **「許可する」** にチェックを入れて OK を押し、展開し直してから `install.cmd` を実行してください。
インターネットから取得したファイルには、Windows がそのことを示す情報を付加します。この情報が付いたままだと、Office は自己署名の証明書で署名されたアドインを受け付けません。
`install.cmd` はコピーしたファイルからこの情報を取り除きますが、1.0.0 の `install.cmd` にはこの処理がありません。
`install.cmd` 自体の実行について Windows が確認してきた場合は「実行」を選んでください。

**更新**: LaTeX グループの **更新の確認** を押して更新を承認し、Word を再起動すると新しいバージョンを使えます。
Word の起動時にも、最大 1 日に 1 回、バックグラウンドで確認します。新しいバージョンがあるとボタンが **更新があります** に変わります。
承認するまでダウンロードはしません。自動確認は **起動時に確認** のチェックを外すと無効にできます。
設定と前回の確認結果は `%LOCALAPPDATA%\CorrectEqn\update.json` に保存されます。
新しいバージョンの zip で上と同じ手順を行うこともできます。アンインストールせずにそのまま更新され、展開先が前回と違っても構いません。

**アンインストール**: Windows の「設定 → アプリ」から「CorrectEqn」をアンインストールし、Word を再起動します。
その後、`%LOCALAPPDATA%\CorrectEqn` フォルダーは削除して構いません。

開発者向けのソースからのビルド方法は [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（英語）を参照してください。
