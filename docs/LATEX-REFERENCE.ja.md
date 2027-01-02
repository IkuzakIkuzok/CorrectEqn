# CorrectEqn LaTeX リファレンス

[English](LATEX-REFERENCE.md) · [README](../README.ja.md) · [ユーザーガイド](USAGE.ja.md)

このリファレンスでは、CorrectEqn が変換する LaTeX とその変換方法を説明します。変換の操作は
[ユーザーガイド](USAGE.ja.md)で説明しています。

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
| その他の記号 | `\infty \partial \nabla \forall \exists \emptyset \varnothing \hbar \ell \Re \Im \aleph \angle \prime \dots \ldots \cdots \vdots \ddots`、`\clubsuit \diamondsuit \heartsuit \spadesuit \flat \natural \sharp \wp \surd \triangle \imath \jmath \mathdollar \mathparagraph \mathsection \mathsterling \mathellipsis \tcohm \tcmu \tcperthousand \tcpertenthousand \tccelsius \tccentigrade \tcdegree \cdotp \colon \dotsb \dotsi \dotsm \dotsc \dotso \hdots` |
| AMS symbols | `amssymb` の全記号（「対応していないもの」に挙げたものを除く） |
| エスケープした文字 | `\{ \} \# \% \& \_ \$`、バックスラッシュ + 縦棒（= `\Vert`） |
| 空白 | `\, \: \; \! \quad \qquad ~ \thinspace \medspace \thickspace \negthinspace \negmedspace \negthickspace \nobreakspace \enspace \mspace{…}`、バックスラッシュ + スペース |
| 分数 | `\frac \dfrac \tfrac \cfrac \sfrac \nicefrac \binom \dbinom \tbinom \genfrac`、分子と分母の間に書く `\over \atop \above \overwithdelims \atopwithdelims \abovewithdelims \choose \brace \brack` |
| 根号 | `\sqrt{x}`、`\sqrt[n]{x}`、`\root n\of x`（次数の中の `\leftroot`・`\uproot` は近似変換が必要です） |
| 囲み | `\boxed{…}` |
| 打ち消し線 | `\cancel{…} \bcancel{…} \xcancel{…}` |
| 否定 | `\not` は否定形の文字が存在する場合のみ対応（例: `\not=` `\not\in` `\not\subseteq`）。`\not\leqslant` などは Word が斜線を重ねて表示できないためエラーになります。 |
| 上付き・下付き | `x^a`、`x_a`、`x_a^b`、土台のない添字（`{}^{14}C`）、`\prescript{上付き}{下付き}{本体}` |
| 大型演算子 | `\sum \prod \coprod \int \iint \iiint \oint \bigcup \bigcap \bigoplus \bigotimes`（上下限、`\limits` / `\nolimits` 付きも可）、`\bigodot \bigsqcup \biguplus \bigvee \bigwedge \iiiint`、四隅の添字 `\sideset{_a^b}{_c^d}\sum` |
| 関数 | `\sin \cos \tan \cot \sec \csc \arcsin \arccos \arctan \sinh \cosh \tanh \coth \log \ln \lg \exp \dim \ker \deg \arg \hom`、`\operatorname{…}` |
| 極限型の関数 | `\lim \max \min \sup \inf \liminf \limsup \Pr \det \gcd \injlim \projlim`、`\operatorname*{…}`（`\operatornamewithlimits{…}` も同じ）（上下限は、ディスプレイスタイルでは名前の下と上に、それ以外では横に置かれます。`\limits` / `\nolimits` を付けるとそれに従います） |
| 括弧 | `\left … \middle … \right`（中身に合わせて伸びる）、`\big \Big \bigg \Bigg` とその `l` / `r` / `m` 付き（大きさは反映されず、通常の大きさの括弧になります）；`\ab(…)`（physics2；`[ ] \{ \} < > \lbrace \langle \vert \Vert`、縦棒、バックスラッシュ + 縦棒にも対応；`\ab*`、`\ab\big` … `\ab\Biggg`）、`\pab \bab \Bab \vab \aab \Vab` |
| 括弧に使える文字 | `( ) [ ] / . \{ \} \langle \rangle \lfloor \rfloor \lceil \rceil \lvert \rvert \lVert \rVert \vert \Vert`、縦棒、バックスラッシュ + 縦棒、`\lbrace \rbrace \backslash` |
| アクセント | `\hat \widehat \bar \tilde \widetilde \vec \dot \ddot \acute \grave \breve \check`、`\mathring \dddot \ddddot`、`\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` |
| 上下に置くもの | `\overline \underline \overbracket \underbracket \overparen \underparen \overbrace{…}^{…} \underbrace{…}_{…} \overset \stackrel \underset \overrightarrow \overleftarrow \overleftrightarrow \underrightarrow \underleftarrow \underleftrightarrow` |
| 剰余 | `\bmod \pmod{n} \mod{n} \pod{n}` |
| 見えない数式・寸法の調整 | `\phantom \hphantom \vphantom \mathstrut \smash \mathrlap` |
| 数式のグループ | `\ensuremath{…}` |
| 色 | `\color{spec}`、`\textcolor{spec}{x}`。xcolor の基本色名: red, green, blue, brown, lime, orange, pink, purple, teal, violet, cyan, magenta, yellow, olive, black, darkgray, gray, lightgray, white。`[model]{values}` による `rgb`、`RGB`、`HTML`、`gray` モデル |
| 書体 | `\mathrm \mathit \mathbf \mathsf \mathtt \mathbb \mathcal \mathfrak \boldsymbol \bm \mathnormal` |
| テキスト | `\text{…} \textrm{…} \mbox{…} \textbf{…} \textit{…}`（空白も保持） |
| 行列 | `matrix pmatrix bmatrix Bmatrix vmatrix Vmatrix smallmatrix array`（`array` は `l c r`、`*{n}{…}`、`[t]`/`[b]`/`[c]`、両端の `@{}`） |
| 積み重ね | `\substack{…}`、`subarray`（`{c}` または `{l}`） |
| 場合分け | `cases`（列は左揃え、括弧は伸びる） |
| 複数行 | `align align* alignat alignat* gather gather* equation equation* xalignat xalignat*`（別行立てのみ、数式全体として）、`aligned alignedat gathered split`（どこでも）。`&` で LaTeX と同じように位置を揃えます。 |
| 式番号 | `\tag{…} \tag*{…} \notag \nonumber \label{…}` |
| 数式スタイル | `\displaystyle \textstyle \scriptstyle \scriptscriptstyle` |

`equation`、`equation*`、`align`、`align*`、`alignat`、`alignat*`、`xalignat`、`xalignat*`、`gather`、`gather*` と、近似変換での `multline`、`multline*`、`flalign`、`flalign*`、`xxalignat` は、それぞれ数式全体として書きます。環境の前には `\color` だけを書け、後ろには何も書けません。数式の終わりのピリオドやコンマは、`\begin{equation}x=1.\end{equation}` のように環境の中、`\end` の前に書いてください。環境の前後に文字を書いた場合、環境を 2 つ並べた場合、`\frac` などのコマンドの中に環境を書いた場合はエラーになります。選択範囲が別行立て数式になる条件は、ユーザーガイドの[インライン数式と別行立て数式](USAGE.ja.md#インライン数式と別行立て数式)で説明しています。

`aligned`・`alignedat`・`gathered`・`split` の中の `\tag` と `\tag*` は、その環境が別行立ての数式全体のときだけ使えます。
数式の中に、環境以外の数式要素を生成するものがあってはいけません。波括弧、`\label`、`\color` や、環境を囲む
`\textcolor` と書体のコマンドは数式要素を生成しません。記号、テキスト、`\,` や `\quad` などの空白、`\mathstrut`、
2 つ目の環境は数式要素を生成するため、`\tag` がエラーになります。

`\begin{alignat}{n}`・`\begin{alignat*}{n}`・`\begin{alignedat}{n}` は、`align`・`align*`・`aligned` と同じように行を揃えます。列の組は n 個までで、組の間に空白は入りません。空白が必要なら、`a &= b &\quad c &= d` のように組の先頭に書いてください。n は 1 から 999 までの数で、2n 個より多いセルのある行はエラーになります。`alignedat` には、`aligned` と同じく `{n}` の前に `[t]`・`[b]`・`[c]` を付けられます。Word は式番号のある数式の列の組を行全体に広げるため、2 組以上ある行を含み、式番号がある `alignat`・`alignat*` と、中に `\tag` を書いた `alignedat` には近似変換が必要です（[近似変換](#近似変換)を参照）。式番号がない場合と、どの行も 1 組以下の場合は、そのまま変換できます。`\begin{xalignat}{n}` と `\begin{xalignat*}{n}` は、セルの数の制限が同じ `align` と `align*` です。数式を LaTeX に戻したときは、間に空白のない組は `alignat*`（別行立ての数式全体のとき）または `alignedat` に、`\quad` 分の間隔のある組は `align`・`align*`・`aligned` になります。

書体コマンドの入れ子は LaTeX に従い、内側の指定が優先されます。`\boldsymbol` / `\bm` は太字を追加します。
`\mathit` 内の数字は立体のままで、`\mathnormal` の数字はオールドスタイルにはなりません。Word に該当する数字がないためです。

`\!`、`\negthinspace`、`\negmedspace`、`\negthickspace` は、Word の数式に負の空白がないため無視されます。

`\mspace{…}` は幅を mu で指定します（18mu が 1 em）。3mu・4mu・5mu・9mu・18mu・36mu は、それぞれ `\,`・`\:`・`\;`・`\enspace`・`\quad`・`\qquad` の空白になります。`\mspace{\thinmuskip}`・`\mspace{\medmuskip}`・`\mspace{\thickmuskip}` は 3mu・4mu・5mu を表し、`\mspace{6\thinmuskip}`（18mu）のように係数も付けられます。伸び縮みの指定（`plus …`、`minus …`）は、Word が数式を本来の幅で組むため無視されます。幅が 0 以下なら、`\!` と同じく空白になりません。その他の幅には近似変換が必要です。

ディスプレイスタイルまたはテキストスタイルの `,` と `;` の後には、同じグループ・セル・数式の中で別の数式要素が続く場合に細い空白が入ります（続く数式要素を探すときは、空白コマンド、`\label`、`\color`、`\tag`、スタイル切り替えを飛ばします）。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。グループ・セル・数式・`\left…\right` の区間・大型演算子の被演算子の末尾にも入れません。`1{,}5` のように空白を入れたくないときは、`{,}` や `{;}` と書いてください。それ以外の数式要素間の空白は、次の3つの段落で説明するものを除いて Word に任せます。

Word では一部の記号の空白が LaTeX と異なるため、アドインで補正します。`:` は LaTeX と同じく関係記号として空白が入り（`f : A \to B`、`x := y`。`\colon` は句読点のコロンのまま）、`!` と `\triangle` は通常の記号として、`\xrightarrow` と `\xleftarrow` は関係記号として空白が入ります。`:` と矢印の前後の空白は空白文字として挿入されます。Word 上で見えるので削除もできます。スクリプトスタイルとスクリプトスクリプトスタイルでは空白を入れません。

`\iff`、`\implies`、`\impliedby` には、amsmath と同じく矢印の前後に `\;` と同じ空白が入ります。`align`、`align*`、`aligned` では、列の組（`a &= b & c &= d`）の間に `\quad` と同じ空白が入ります。`align` と `align*` では、LaTeX は組を行全体に広げますが、Word では `\quad` 分の間隔になります。式番号の付いた行では、Word も組を行全体に広げます。

`\And` は、amsmath と同じ空白の付いたアンパサンドです。前後に `\;` が入り、amsmath では関係記号なので、ディスプレイスタイルとテキストスタイルではその外側に関係記号の空白も入ります（ほかの関係記号の隣、開き括弧や句読点の後、閉じ括弧や句読点の前、グループの最初と最後、スクリプトスタイルとスクリプトスクリプトスタイルでは入りません）。Word は `&` に関係記号の空白を付けないため、これらの空白は `:` の前後と同じく空白文字として入り、アンパサンドと前後の `\;` の空白はひとまとまりのボックスになります。`align`・`aligned` などの整列環境でも、このアンパサンドは揃え位置になりません。数式を LaTeX に戻したときは `\And` になります。

`align`、`align*`、`aligned`、`split`、`gather`、`gather*`、`gathered` と、番号や `\tag` の付いた別行立ての数式でも、`\&` はアンパサンドになり、揃え位置にはなりません。以前の版の CorrectEqn でこれらに変換した数式では、このアンパサンドが揃え位置として扱われ、表示されていませんでした。LaTeX エディタで数式を書き直してください。

同じ環境と数式で、`\#` は表示される `#` になり、式番号はその後ろに残ります。以前の版の CorrectEqn でこれらに変換した数式では、この `#` が表示されないか、行の残りが番号の一部として表示されていました。このような数式は LaTeX に戻せないので、LaTeX エディタで書き直してください。

`\sin` や `\lim` などの関数名の直後に書いた括弧・文字・数字は、LaTeX と同じ間隔で表示されます。たとえば `\sin(-x)`、`\lim_{x\to0} f(x)`、`\sin 2x` に余分な隙間は入りません。Word ではこれらが関数の引数になりますが、間隔を合わせるためのもので、関数が何に作用するかを表すものではありません。`\sin x, y` では、カンマの前に Word によって小さな隙間が入ります。

`\sfrac` と `\nicefrac` は斜めの分数になります。

`\over`・`\atop`・`\choose` など分子と分母の間に書くコマンドは、LaTeX と同じく、そのコマンドを含むまとまりを分けます。同じ波括弧、`\left … \right` の区間（`\left`・`\middle`・`\right` の間）、環境のセル、または数式全体のうち、コマンドより前が分子、後が分母になります。`a+b\over c` は `a+b` と `c` の分数です。`a+\frac{b}{c}` にするには `a+{b\over c}` と書きます。一つのまとまりにはこうしたコマンドを一つしか書けません。また、同じまとまりでコマンドより前に `\color` を書くとエラーになります。LaTeX ではその色が分数の線と分母にもつくためです。`\genfrac{l}{r}{t}{s}{a}{b}` の区切り記号 l と r は、両方とも空にするか両方とも指定します（なしは `.`）。線の太さ t は空（通常の線）か `0pt`（線なし）、スタイル s は空か 0〜3（ディスプレイ・テキスト・スクリプト・スクリプトスクリプト）です。`\above` と `\abovewithdelims` は、コマンドの後に太さを書きます（`a\above 0pt b`）。

`\smash{x}`（または `[tb]`）はベースラインより上の高さと下の深さを、`[t]` は上側だけ、`[b]` は下側だけをゼロにします。`\mathrlap{x}` は内容を表示したまま幅をゼロにします。

`\mathstrut` は `\vphantom{(}` と同じです。

`mathcomp` の記号 `\tcohm` と `\tcmu` は立体のオーム記号（U+2126）とマイクロ記号（U+00B5）、`\tcperthousand`・`\tcpertenthousand`・`\tccelsius`（`\tccentigrade`）・`\tcdegree` はパーミル記号（U+2030）・パーミリアド記号（U+2031）・セルシウス度記号（U+2103）・度記号（U+00B0）です。数式を LaTeX に戻したときは、コマンドではなくこれらの文字になります（オーム記号とマイクロ記号は `\mathrm{…}` の中）。

数式を LaTeX に戻したとき、`\mathbb{…}`・`\mathcal{…}`・`\mathfrak{…}`・`\mathtt{…}` の中には文字・数字と数字の間の小数点だけが入り、それ以外の文字はこれらのコマンドの外に書かれます（これらの書体では形が変わらないため）。たとえば `\mathbb{A+B}` は `\mathbb{A}+\mathbb{B}`、`\mathbb{\in}x` は `\in x` になります。`\boldsymbol{…}`・`\bm{…}` の中と `\mathsf{…}` には当てはまりません。これらの書体で名前を書いた関数は、関数全体がコマンドの中に入ります。たとえば `\mathcal{\sin x}` は `\mathcal{\sin\mathcal{x}}` になります。

`\liminf`・`\limsup` と amsmath の `\injlim`・`\projlim` は、名前の中に細いスペース（U+2009）を含む関数名「lim inf」「lim sup」「inj lim」「proj lim」です。以前の版の CorrectEqn で変換した数式はスペースのない「liminf」「limsup」のままで、LaTeX に戻すと `\operatorname*{liminf}`（上下限が名前の横にある場合は `\operatorname{liminf}`）になり、見た目は変わりません。上下限の位置を変えずに新しい見た目にするには、LaTeX エディタで `\operatorname*{liminf}` を `\liminf` に、`\operatorname{liminf}` を `\liminf\nolimits` に書き直してください（`limsup` も同様です）。`\Hat \Check \Tilde \Acute \Grave \Dot \Ddot \Breve \Bar \Vec` は `\hat` … `\vec` と同じアクセントで、`\hdots` は `\ldots` と同じです。数式を LaTeX に戻したときは、小文字のアクセントと `\dots`（下の段落の場合は `\ldots`）になります。

`\dots` は、amsmath を使った LaTeX と同じく、直後のトークンで点の種類を決めます。`+`・`-`・`*`・`=`・`<`・`>`・`:`、二項演算子や関係のコマンド（`\times`・`\cdot`・`\le`・`\in`・`\mid`・`\to`・`\implies` など）、`\not`、`\And`、大型演算子（`\sum`・`\prod`・`\bigcup`・`\int` など）の前と、これらを `\boldsymbol{…}`・`\bm{…}` で書いたものの前では中央の点（`\cdots` と同じ）になります。それ以外、たとえば `,`・文字・数字・括弧・ほかのコマンド（関係として働く `\xrightarrow`・`\xleftarrow`・`\bigm|`・`\stackrel`・`\overset` を含む）の前、グループの終わり、波括弧なしで書いたコマンドの引数（`\hat\dots`）ではベースライン上の点（`\ldots` と同じ）になります。LaTeX と同じく、`\neq`・`\ne`・`\cong`・`\notin`・`\bowtie`・`\models` と縦の矢印 `\uparrow`・`\downarrow`・`\Uparrow`・`\Downarrow`・`\updownarrow`・`\Updownarrow` の前ではベースライン上の点です。直接入力した関係の文字（`≤`・`→` など）とマイナス記号 `−` の前では中央の点、それ以外の直接入力した文字（`×` など）の前ではベースライン上の点です。マクロは先に展開されるため、マクロの前の `\dots` はマクロの定義の内容で決まります。`\ldots`・`\hdots`・`\mathellipsis`・`\dotsc`・`\dotso` は常にベースライン上の点、`\cdots`・`\dotsb`・`\dotsm`・`\dotsi` は常に中央の点です。数式を LaTeX に戻したときは、中央の点は `\cdots`、ベースライン上の点は `\dots` になり、`\dots` では中央の点になる位置では `\ldots` になります（`a+\ldots+b`）。

amsmath がマクロの定義の先頭に置いてマクロの前の点を決める `\DOTSB`・`\DOTSI`・`\DOTSX` は、何も出力しません。直後が `\DOTSB`・`\DOTSI` の `\dots` は中央の点、`\DOTSX` の `\dots` はベースライン上の点になります。マクロの先頭ではなく数式に直接書いた `\DOTSB`・`\DOTSI` の前でも中央の点になります（LaTeX ではベースライン上の点です）。これらを波括弧なしでコマンドの引数にすることはできません。これらで始まるマクロを引数にした場合も同じです（`x^\DOTSB b`）。引数は波括弧で囲んでください（`x^{\DOTSB b}`）。

`\operatorname{…}`・`\operatorname*{…}`・`\operatornamewithlimits{…}` の引数は関数名で、全体が 1 つの立体の名前になります。名前の中の文字は書いたとおりに残り、`-`・`*`・`'` もハイフン・アスタリスク・アポストロフィのままです（Word では数式用の記号の形で表示されます）。空白は無視されます。名前に空白を入れるには、`\,`（`\operatorname*{arg\,max}` のように）、`\:`、`\;`、`\ `、`~`、`\enspace`、`\quad`、`\qquad` を使います。`\{ \} \# \% \& \_ \$` はその文字に、`\alpha` や `\backslash` などの記号のコマンドはその記号になります。そのほかのコマンド、`\\`、`^ _ & # $` は名前の中に書けません。以前の版の CorrectEqn で変換した数式では、引数がコマンドも含めて書いたとおりの文字のまま残っています（「arg\,max」など）。LaTeX に戻すと、バックスラッシュは `\backslash`、空白は `\ ` になり（`\operatorname*{arg\backslash,max}`）、見た目は変わりません。意図した見た目にするには、LaTeX エディタで名前を本来の形に書き直してください（例: `\operatorname*{arg\backslash,max}` を `\operatorname*{arg\,max}` に）。`~` や `^` を含む名前は LaTeX に戻せません。

`\text{…}`・`\textrm{…}`・`\mbox{…}`・`\textbf{…}`・`\textit{…}` の引数では、`\& \% \$ \# \_ \{ \}` はその文字に、`\textbackslash` はバックスラッシュになります。`\&` で書いたアンパサンドと `\#` で書いた `#` は、上で `\&` について挙げた環境の中でも表示されます。そのほかは書いたとおりに残ります。`%` はコメントではなく文字になります。`\alpha` などのコマンドもバックスラッシュを含めて書いたとおりに残ります。以前の版の CorrectEqn で変換した数式では、これらのエスケープがバックスラッシュ付きのまま残っています（「a\&b」など）。LaTeX に戻すと、バックスラッシュは `\textbackslash` になり（`\text{a\textbackslash\&b}`）、見た目は変わりません。意図した見た目にするには、LaTeX エディタで本来の形に書き直してください（例: `\text{a\textbackslash\&b}` を `\text{a\&b}` に）。

`\tag{…}` と `\tag*{…}` の引数も同じように読み取ります。上のエスケープはその文字になり、`$` 以外は書いたとおりに残ります。`$` で囲んだ部分は、LaTeX と同じく数式になります。`\tag{A}` は立体の A、`\tag{$A$}` は斜体の A です。`$` の間には、文字・数字・記号と空白のコマンドを書けます。`\mathrm{d}` や `\mathbf{A}` のような数式の書体や、色も指定できます。分数・添字・根号・アクセント・`\left…\right`、`\scriptstyle` のような大きさのコマンド、`\sin` のような関数は書けません。`\label` の付いた数式では、`\tag{\&}`・`\tag{\&$A$}` や `$` の間に書いたもの（`\tag{$\#$1}`）のように、アンパサンドや `#` が単独で入る番号は書けません。Word が参照でそれを表示できないためです。以前の版の CorrectEqn で変換した数式では番号が数式なので、LaTeX に戻すと `$` で囲まれ（`\tag{$1$}`）、見た目は変わりません。アンパサンドや `#` を含む番号は LaTeX に戻せません。番号を新しい見た目にするには、LaTeX エディタで書き直してください（例: `\tag{$1$}` を `\tag{1}` に）。

数式を LaTeX に戻したとき、太字のテキストは `\textbf{…}`、斜体のテキストは `\textit{…}` になります。Word で太字や斜体を設定したテキストも同じです。太字かつ斜体のテキストは LaTeX に戻せないため、それを含む数式は LaTeX エディタで開けません。

`\overbracket`・`\underbracket`・`\overparen`・`\underparen` にも、`\overbrace`・`\underbrace` と同様に、上に置く括弧には `^`、下に置く括弧には `_` で注釈を付けられます。

`\prescript{上付き}{下付き}{本体}` は本体の前に添字を置きます。空の添字や、コマンドの後に通常の添字を付ける形にも対応します。

`\sideset{_a^b}{_c^d}\sum` は大型演算子の四隅に添字を置きます（`{'}` のようなプライムも使えます）。`\sideset` の演算子の後に書いた上下限は、ディスプレイスタイルでは上下に、それ以外では横に置かれます（`\limits` / `\nolimits` があればそれに従います）。`\sideset` はディスプレイスタイル以外では近似変換が必要です（[近似変換](#近似変換)を参照）。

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

`\genfrac{l}{r}{t}{s}{a}{b}` のスタイルの引数 s は分数全体のスタイルを決めます。0 は `\dfrac`、1 は `\tfrac`、2 と 3 は分数の前の `\scriptstyle`・`\scriptscriptstyle` と同じように働きます。そのまま変換できる場合と近似になる場合も、これらのコマンドと同じです。

`\substack{…}` と `subarray` は、`\sum_{\substack{0<i<m\\0<j<n}}` のような大型演算子の上下の式のために、スクリプトスタイルの行を 1 列に積み重ねます。`\substack` と `\begin{subarray}{c}` は行を中央揃えにし、`\begin{subarray}{l}` は左揃えにします。行は `\\` で区切り、`&` はエラーになります。そのまま変換できる場合と近似になる場合は `smallmatrix` と同じです。

`array` は `l c r` の列指定、入れ子を含む `*{n}{…}` の繰り返し（最大 255 列）、縦位置 `[t]`/`[b]`/`[c]` に対応します。列間は 1em、両端は 0.5em で、両端の `@{}` はその余白を取り除きます。縦罫線、行頭の `\hline` と `\cline`、列間の `@{}` は通常の変換ではエラーになり、近似変換では削除されます。その他の列型と `@{text}` には対応していません。

`\mathrlap[style]{x}` のオプションには上記 4 個のスタイルコマンドのいずれか（前後の空白可）、または空の指定を使えます。それ以外のオプションは通常の変換ではエラー、近似変換では削除されます。`\mathllap` と `\mathclap` は近似変換が必要で、文字を重ねて表示する効果は失われますが、オプションのスタイル指定は反映されます。

`\cfrac[c]{a}{b}` は `\cfrac{a}{b}` と同じです。オプション `l` と `r` には近似変換が必要で、その他のオプションはエラーになります。

## マクロ定義

**挿入 → LaTeX → マクロ定義** で開く定義ファイルには、次の規則で定義を書きます（ユーザーガイドの
[マクロ](USAGE.ja.md#マクロ)を参照）。例:

```latex
\newcommand{\R}{\mathbb{R}}
\newcommand\abs[1]{\left|#1\right|}
\DeclareMathOperator{\tr}{tr}
```

ファイルには空白、`%` コメント、`\newcommand`、`\renewcommand`、`\DeclareMathOperator` を書けます（`*` 付きの演算子は `\lim` と同様に、ディスプレイスタイルでは上下限を下と上に、それ以外では横に置きます）。`\DeclareMathOperator` に与える名前は、`\operatorname` の引数と同じ規則で読まれます（前述の `\operatorname` の説明を参照）。
名前には半角英字を使い、大文字と小文字は区別します。`\newcommand` と `\renewcommand` はマクロ名を囲む波括弧を省略できます。
`*` 付きの形も書けますが、`*` の有無で動作は変わりません。引数の個数は 0～9 個で、1 個以上の場合は `[1]`～`[9]` で指定し、定義の中では `#1`～`#9` で参照します。
既存のマクロや組み込みコマンドを置き換えるには `\renewcommand` を使います。`\newcommand` で既知の名前は定義できません。
引数は波括弧で囲んだグループまたは単一トークンです。テキストやタグの中も含めて入れ子のマクロを展開し、
1 回の変換で 1000 回を超える展開はエラーになります。

LaTeX と同様に、`[n][default]` で n 個の引数のうち最初の引数を省略可能にできます。
たとえば `\newcommand{\name}[2][D]{(#1|#2)}` に対して、`\name[value]{x}` は最初の引数を指定し、
`\name{x}` は既定値を使います。このようなマクロの直後の `[` は常に省略可能な引数の開始になります。
角括弧そのものを書くには `{[}` と書いてください。

選択範囲内の `\newcommand` などの定義には対応していません。定義ファイルでも `\def`、`\let`、
`\newenvironment` は使えません。

## 近似変換

近似変換は通常の変換に失敗したときに試みます。確認画面については、ユーザーガイドの
[近似変換](USAGE.ja.md#近似変換)を参照してください。近似変換は以下の規則に従います。

未対応の色指定は削除され、確認画面にも表示されます。下の一覧にあるコマンドのうち、引数を取るものについては、省略可能な引数や `*` 付きの形には対応しません。ただし `\mathllap` と `\mathclap` は例外です。省略可能な引数によるスタイル指定は反映されますが、文字を重ねて表示する効果は失われます。

`\sfrac[instance]{a}[separator]{b}`、`\nicefrac[font]{a}{b}`、`\overbracket[thickness][height]{x}`、`\underbracket[thickness][height]{x}` のオプションは通常の変換ではエラーになります。近似変換ではオプションを削除し、該当するコマンドをそれぞれ一度ずつ一覧に表示します。無効な `\smash` オプションはどちらの変換でもエラーになります。

`\genfrac`・`\above`・`\abovewithdelims` の 0 以外の線の太さは、通常の変換ではエラーになります。Word の分数の線の太さは一つだけなので、近似変換では通常の線で描き、コマンドごとに 1 回表示します（`\genfrac{…}{…}{…}{…}{a}{b}` → `\genfrac{…}{…}{}{…}{a}{b}`、`\above…` → `\over`、`\abovewithdelims…` → `\overwithdelims…`）。

`\sqrt[…]` や `\root … \of` の次数の中の `\leftroot{n}`・`\uproot{n}` は厳密な変換ではエラーになります。Word では次数の位置を動かせないため、近似変換ではこれらを削除し、コマンドごとに 1 回表示します。

行間指定 `\\[length]` と `\\*[length]` は通常の変換ではエラーになります。近似変換では行間指定を削除し、
複数行に指定があっても `\\[…]` → `\\` を一度だけ一覧に表示します。Word の行間指定は個々の行ではなく配列全体に適用されるためです。
閉じる `]` がないオプションは、どちらの変換でもエラーになります。

`\mspace{…}` の幅が 0 より大きく、3mu・4mu・5mu・9mu・18mu・36mu のどれでもない場合、通常の変換ではエラーになります。近似変換ではこれらのうち最も近い空白を使い、0 のほうが近ければ空白を入れず、差が同じなら狭いほうを選びます。一覧には異なる引数ごとに一度ずつ、`\mspace{2mu}` → `\,`、`\mspace{1mu}` → 削除 のように表示します。

`array` の縦罫線、`\hline`、`\cline`、列間の `@{}` は通常の変換ではエラーになります。近似変換ではこれらを削除し、種類ごとに一度ずつ、最初に現れた順に一覧に表示します。

`multline` と `multline*` は通常の変換ではエラーになります。近似変換では各行を `gather` の行として、すべて中央にそろえます（LaTeX では最初の行が左寄せ、最後の行が右寄せになります）。一覧には `\begin{multline}` → `\begin{gather}`（星付きは `\begin{multline*}` → `\begin{gather*}`）を一度だけ表示します。`multline` の式番号は 1 つで、最後の行に付きます。`\tag`・`\label`・`\notag` はどの行に書いてもかまいません。`\tag` と `\label` はそれぞれ 1 回までです。

`flalign`・`flalign*`・`xxalignat` は通常の変換ではエラーになります。Word では最初の列の組を左端に、最後の組を右端に寄せられないため、近似変換ではそれぞれ `align`・`align*`・`align*` として変換し、一覧には `\begin{flalign}` → `\begin{align}`、`\begin{flalign*}` → `\begin{align*}`、`\begin{xxalignat}{…}` → `\begin{align*}` を一度だけ表示します。LaTeX と同じく、`xxalignat` の中の `\tag` はエラーになります。

式番号（`alignat` の番号または `\tag`）がある `alignat` と `alignat*`、および中に `\tag` を書いた `alignedat` は、2 組以上ある行を含むと、Word が式番号のある数式の列の組を行全体に広げるため、通常の変換ではエラーになります。近似変換ではそれぞれ `align`・`align*`・`aligned` として変換し、一覧には `\begin{alignat}{…}` → `\begin{align}`、`\begin{alignat*}{…}` → `\begin{align*}`、`\begin{alignedat}{…}` → `\begin{aligned}` を一度だけ表示します。

`\cfrac[l]{a}{b}` と `\cfrac[r]{a}{b}` は、Word では分子を左端や右端に寄せられないため、通常の変換ではエラーになります。近似変換では `\cfrac` と同じく分子を中央に置き、一覧には `\cfrac[…]{a}{b}` → `\cfrac{a}{b}` を一度だけ表示します。

`\hdotsfor{n}` は、Word では複数のセルにまたがる点の並びを描けないため、通常の変換ではエラーになります。近似変換では、行列・`array`・`cases` のセル（`subarray` は除く）にそれだけを書きます。そのセルと続く n − 1 個のセルを `\ldots & … & \ldots` のようにベースライン上の点で埋め、一覧には異なる引数ごとに一度ずつ、`\hdotsfor{3}` → `\ldots & \ldots & \ldots` のように表示します。間隔のオプション（`\hdotsfor[1.5]{3}`）は削除します。

`\displaybreak` にはオプション（`\displaybreak[4]`）を付けられ、コマンドと一緒に削除されます。

`\sideset` は amsmath と同じく演算子をディスプレイの大きさで描きます。Word で再現できない位置（インライン数式、テキストスタイルの分数、添字の中）では通常の変換はエラーになります。近似変換では Word の演算子の大きさのまま変換し、`\sideset` を「（演算子の大きさの指定は反映されません）」として一覧に表示します。

- `\shortmid` → `\mid`; `\shortparallel` → `\parallel`; `\nshortmid` → `\nmid`; `\nshortparallel` → `\nparallel`; `\thicksim` → `\sim`; `\thickapprox` → `\approx`; `\smallsmile` → `\smile`; `\smallfrown` → `\frown`; `\smallsetminus` → `\setminus`; `\varpropto` → `\propto`
- `\varsubsetneq` → `\subsetneq`; `\varsupsetneq` → `\supsetneq`; `\varsubsetneqq` → `\subsetneqq`; `\varsupsetneqq` → `\supsetneqq`; `\lvertneqq` → `\lneqq`; `\gvertneqq` → `\gneqq`; `\lhd` → `\vartriangleleft`; `\rhd` → `\vartriangleright`; `\unlhd` → `\trianglelefteq`; `\unrhd` → `\trianglerighteq`
- `\arrowvert` → `\vert`; `\Arrowvert` → `\Vert`; `\bracevert` → `\vert`; `\lgroup` → `(`; `\rgroup` → `)`; `\ldotp` → `.`; `\smallint` → `\int`; `\idotsint` → `\int\cdots\int`; `\varlimsup` → `\limsup`; `\varliminf` → `\liminf`; `\varinjlim` → `\injlim`; `\varprojlim` → `\projlim`
- `\pmb{x}` → `\boldsymbol{x}`; `\mathpunct{x}` → `x\,`; `\mathord{x}` → `x`; `\mathopen{x}` → `x`; `\mathclose{x}` → `x`; `\tcdigitoldstyle{x}` → `\mathrm{x}`; `\mathclap{x}` → `x`; `\mathllap{x}` → `x`; `\vspace{…}` → 削除; `\hfill` → 削除; `\displaybreak` → 削除; `\raisetag{…}` → 削除; `\shoveleft{x}` → `x`; `\shoveright{x}` → `x`

近似変換で取り除かれる `\hfill`・`\vspace{…}` の前の `\dots` は、そのコマンドの次のトークンで点の種類を決めます。`\smallint`・`\pmb{…}` の前の `\dots` は、置き換え先の `\int`・`\boldsymbol{…}` の前と同じ点になります。たとえば `a\dots\smallint b` は、LaTeX ではベースライン上の点ですが、中央の点になります。

## 対応していないもの

以下のうち特に断りのないものは、「対応していないコマンドです」または「対応していない環境です」というエラーになります。

- **環境**: `multline`・`flalign`・`flalign*`・`xxalignat`（近似変換で変換できます）、`eqnarray`、および上の表にない環境
- **`array` の機能**: `\multicolumn`、列指定の `@{text}`、`!{…}`、`>{…}`、`<{…}`、列型 `p{…}`、`m{…}`、`b{…}`、`w{…}{…}`。どちらの変換でもエラーになります。
- **コマンド**: `\mathop`、および上の表にないコマンド。`\ref`、`\eqref`、`\pageref` は数式の外でのみ使え（ユーザーガイドの[参照とラベル](USAGE.ja.md#参照とラベル)を参照）、数式の中では使えません。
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
