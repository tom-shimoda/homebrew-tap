# roamion-agent Homebrew Formula の【テンプレ】
# 配布対象: linux-x64 / darwin-arm64 の 2 platform（Intel Mac は D11 で対象外、Windows は Scoop で後続）
#
# ここはテンプレであり、配布に使われる実体ではない。tag(v*) push 時に
# `.github/workflows/release.yml` の publish ジョブがこのファイルをコピーし、
#   - version を tag から
#   - REPLACE_WITH_SHA256_* を各 tarball の実 sha256 から
#   - bottle の root_url の version と sha256 を、同ジョブが packaging/build/bottle.sh で
#     組んだ bottle から
# 置換して tap リポジトリ（tom-shimoda/homebrew-tap）の Formula/roamion-agent.rb へ push する。
# → **sha256 と version を手で書き換えないこと**（次のリリースで CI に上書きされる）。
#
# この Formula は **bottle 付き**で配る。理由は速度ではなく、bottle が無いと macOS で
# 「ソースからビルドする」経路に入り、Command Line Tools が古いだけで `brew upgrade` が
# fatal で落ちるため（下の bottle ブロックのコメントに詳細）。
#   利用者側:  brew tap tom-shimoda/tap && brew install roamion-agent
#
# url は **public 配布リポ tom-shimoda/roamion-agent** の Release アセットを指す（D9）。
# ソースリポ(roamion)は private のままで、private リポの Release は匿名 DL 不可＝brew から取れないため。
#
# ローカル検証（tap 不要 / sha256 を実値にした複製で行う）:
#   brew install --build-from-source ./roamion-agent.rb
#   ruby -c ./roamion-agent.rb            # 構文チェック
#
# Windows(win32-x64) は receive.js の .exe/HOME 対応・常駐テンプレ完了後に別途対応。

class RoamionAgent < Formula
  desc "Dial-out agent bridging Claude Agent SDK sessions to roamion central"
  homepage "https://roamion.tomolabo.jp"
  version "0.1.47"
  license "ISC"

  on_macos do
    # Intel Mac(darwin-x64) は配布対象外（D11）。GitHub Actions の x86_64 macOS イメージが
    # 2027-08 で終了する一方 macOS runner は課金分数を 10 倍消費するため、ビルドを畳んだ。
    # depends_on を書かずに url を未定義のままにすると "no available formula" 系の
    # 分かりにくいエラーになるので、arch 要件として明示して失敗させる。
    depends_on arch: :arm64
    url "https://github.com/tom-shimoda/roamion-agent/releases/download/v#{version}/roamion-agent-#{version}-darwin-arm64.tar.gz"
    sha256 "75a34b89ebead52abde325ec16c2f5c41ad49de754bc2b822860fc36e4fede0c"
  end

  on_linux do
    # linux-arm64 は将来対応（CI マトリクスに arm64 runner 追加後）。それまでは明示的に弾く。
    depends_on arch: :x86_64
    url "https://github.com/tom-shimoda/roamion-agent/releases/download/v#{version}/roamion-agent-#{version}-linux-x64.tar.gz"
    sha256 "93a4b91b7e35a17747d364ad22fe63cbe7dd8be6497f4b78a8026da158c539d6"
  end

  # ── bottle ────────────────────────────────────────────────────────────────
  # **これは「ビルドを速くするため」ではなく「macOS の更新を止めないため」にある。**
  #   bottle の無い Formula は、中身が事前ビルド済みバイナリでも Homebrew からは
  #   「ソースからビルドする」経路として扱われる。その経路では
  #   `FormulaInstaller#install` が `unless pour_bottle?` で
  #   `perform_build_from_source_checks` を通り、macOS では
  #   `check_clt_minimum_version` などが **fatal** で走る。結果、1 バイトも
  #   コンパイルしないのに **Command Line Tools が古いだけで `brew upgrade` が
  #   exit 1 で落ちる**（2026-10-26 に mac の自己更新が実際にこれで失敗した:
  #   "brew upgrade failed (exit 1): ... Command Line Tools for Xcode 27.0"）。
  #   bottle があれば `pour_bottle?` が真になり、このチェックごと通らない。
  #   Linux に CLT チェックは無いため、今まで Linux だけが素通りしていた。
  #
  # 【tag に arm64_big_sur を使う理由 — 将来の macOS に追従しなくて済ませる】
  #   Homebrew は tag が完全一致しなくても `find_older_compatible_tag`
  #   （extend/os/mac/utils/bottles.rb）で「**実行中の macOS 以下**のバージョンの
  #   tag」へフォールバックする。したがって最も古い tag を 1 つ置いておけば
  #   Big Sur 以降のすべての macOS で引ける —— **新しい macOS が出るたびに
  #   tag を足す運用が要らない**。中身は OS 非依存の自己完結バイナリなので、
  #   「Big Sur でビルドした」という tag の字義は実態に影響しない。
  #
  #   ⚠️ ただし **永久ではない**。`macos_version.rb` に
  #     # odisabled: remove support for Big Sur and macOS x86_64 September (or later) 2027
  #   とあり、`big_sur` が SYMBOLS から外れると `Tag#to_macos_version` が
  #   `MacOSVersion::Error` を投げ、`find_older_compatible_tag` が rescue して
  #   **この tag を候補から落とす**。そうなると bottle が引けず build-from-source に戻り、
  #   **CLT fatal がそのまま再発する**（しかもエラー文は「CLT が古い」としか言わないので
  #   原因に辿り着きにくい）。2027 年までに、当時サポートされている最古の tag へ更新すること。
  #
  # 【cellar :any_skip_relocation の意味】
  #   Mach-O / ELF の install_name 書き換えが不要（Homebrew 製の共有ライブラリを
  #   参照しない自己完結バイナリ）という宣言。**テキストファイルのプレースホルダ
  #   置換は skip_relocation でも実行される**ので、下の install が書く env script の
  #   `@@HOMEBREW_CELLAR@@` / `@@HOMEBREW_PREFIX@@` は pour 時に実パスへ戻る
  #   （駆動するのは bottle 内 INSTALL_RECEIPT.json の `changed_files`。
  #    生成は packaging/build/bottle.sh）。
  #
  #   ⚠️ **Linux ではこの宣言が条件付きでしか信用されない。**
  #   `extend/os/linux/bottle_specification.rb` が
  #     「bottle を作った Homebrew が 5.1.15 以上のときだけ skip_relocation を認める」
  #   としているため、bottle 内 INSTALL_RECEIPT.json の `homebrew_version` が
  #   それ未満だと **keg 全体の ELF が patchelf で書き換えられる**（実測で `.interp` が
  #   差し替わり、同梱 claude の sha256 が変わった）。bottle.sh はこの値を 5.1.15 にし、
  #   さらに `linkage_files: []` を保険に入れている。**値を下げないこと。**
  #
  # 【bottle が引けなくても壊れない】
  #   tag が合わない環境（Intel Mac など）では従来どおり上の url から
  #   build-from-source 経路に落ちるだけで、**今より悪くはならない**。
  #
  # root_url の version は `#{version}` で補間できない —— bottle ブロックは
  # BottleSpecification に instance_eval されるため self が Formula ではなく、
  # `version` を呼べないからである。よって CI(release.yml) が sed で埋める。
  bottle do
    root_url "https://github.com/tom-shimoda/roamion-agent/releases/download/v0.1.47"
    sha256 cellar: :any_skip_relocation, arm64_big_sur: "a281b7539556c6df53a0459f386db2da400b77c0299297c6979269222ab4483e"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "383aeb6eac8edd137ee303cc116f751a3c05bfda5748da2b155f24751f8ec77c"
  end

  def install
    # 【重要】native claude を bin に置かないこと。
    #   本物の Claude Code CLI (`claude`) と PATH 上で名前衝突するため、両者は libexec へ隔離する。
    #   roamion-agent は同梱 claude を「env ROAMION_CLI_PATH → dirname(execPath)/claude」の順で解決する。
    #   bin には env script を置き ROAMION_CLI_PATH を明示注入する（symlink 経由の dirname(execPath)
    #   解決は macOS で realpath されない可能性があるため、明示指定のほうが確実）。
    #
    # 【ROAMION_SERVICE_EXEC を渡す理由】
    #   `roamion-agent service install` は systemd unit / launchd plist の ExecStart を作る。
    #   何も渡さないと process.execPath = Cellar のバージョン込み実体パス
    #   (…/Cellar/roamion-agent/<version>/libexec/roamion-agent) になり、`brew upgrade` で
    #   旧 Cellar が消えた瞬間に常駐が起動不能になる。
    #   opt_bin は /opt/homebrew/opt/roamion-agent/bin（常に現行版を指す symlink）なので、
    #   これを ExecStart に使えば upgrade 後も unit の作り直しは不要。
    #   さらに opt_bin/"roamion-agent" は下の write_env_script が生成したラッパー自身なので、
    #   daemon 起動時にも ROAMION_CLI_PATH が注入される（= 隣接 claude の解決も同時に担保）。
    #   ExecStart に libexec の実体を直に指定すると env が無く claude 解決が壊れるため、
    #   必ず「opt_bin のラッパー」を渡すこと。
    libexec.install "roamion-agent", "claude"
    (bin/"roamion-agent").write_env_script libexec/"roamion-agent",
                                           ROAMION_CLI_PATH:     libexec/"claude",
                                           ROAMION_SERVICE_EXEC: opt_bin/"roamion-agent"
  end

  # 注意: brew services（service ブロック）は現状あえて用意していない。
  #   かつての理由は「agent.env を自前で読むフォールバックが無く、brew services が生成する
  #   launchd には env が無いので keep_alive 下で fatal→再起動ループになる」だった。
  #   **Windows 対応（docs/WINDOWS.md §4.5）でフォールバックを実装したため、この前提は解消済み。**
  #   ただし brew services 対応そのものは未検証なので、常駐は引き続き内蔵の
  #   `roamion-agent service install` を案内する（agent.env を systemd の EnvironmentFile /
  #   launchd の source として明示注入する経路）。

  def caveats
    <<~EOS
      この Formula はバイナリを配置するだけです（常駐はしません）。常駐は同梱の
      `roamion-agent service install` で登録してください。

      1) トークンを取得する:
           https://roamion.tomolabo.jp にログイン → agent を新規作成。
           平文トークンは【作成時に一度だけ】表示されます（後から再表示できません）。

      2) 常駐登録（Linux=systemd user unit / macOS=LaunchAgent）:
           roamion-agent service install

         トークンを対話で聞かれます（入力は画面に表示されません）。接続先は
         wss://roamion.tomolabo.jp が既定で、入力したトークンは【登録の前に central へ
         問い合わせて有効性を確認】します（無効なら何も書き込まずに中止）。
         ワンライナーで済ませたい場合:
           roamion-agent service install --token <トークン>
         別の central に繋ぐ場合のみ --url を渡します。

         【注意】--token はコマンドライン引数なので ps / /proc から同一ホストの他ユーザーに
         見えます。スクリプトから登録するなら環境変数を使ってください:
           CENTRAL_URL=wss://roamion.tomolabo.jp AGENT_TOKEN=<トークン> \\
             roamion-agent service install

         既に agent.env を用意済みなら:
           roamion-agent service install --env /path/to/agent.env

         トークンは ~/.config/roamion-agent/agent.env に chmod 600 で保存され、
         unit/plist には直書きされません。

      3) Claude 認証（ユーザー持ち。どちらか一方）:
           - ~/.claude のサブスク認証（`claude` に一度ログイン済みであること）
           - 環境変数 ANTHROPIC_API_KEY（agent.env に追記可）
         常駐はログインユーザー権限で動くため、~/.claude がそのまま使えます。

      4) 状態確認 / 起動・停止 / 解除:
           roamion-agent service status
           roamion-agent service start | stop | restart
           roamion-agent service uninstall           # 常駐解除（agent.env は残す）
           roamion-agent service uninstall --purge   # agent.env も削除

         brew upgrade 後の再登録は不要です。常駐の起動パスにはバージョンに依存しない
         #{opt_bin}/roamion-agent を使うため、upgrade しても壊れません。ただし upgrade は
         ファイルを差し替えるだけで、動いているプロセスは古いバイナリのままです。
         新しいバイナリに切り替えるには:
           roamion-agent service restart

      【v0.1.4 以前から上げた方へ】常駐の起動コマンドが `roamion-agent`（引数なし）から
      `roamion-agent daemon` に変わりました。v0.1.4 以前に登録した unit / plist は
      引数なしのままなので、そのままでは常駐が起動できません（起動→即終了の繰り返しに
      なります）。次を一度だけ実行して登録し直してください:
           roamion-agent service install

      macOS で Gatekeeper に警告された場合（notarization は将来対応）:
        xattr -dr com.apple.quarantine #{opt_libexec}/roamion-agent
        xattr -dr com.apple.quarantine #{opt_libexec}/claude
    EOS
  end

  test do
    # CENTRAL_URL 無しでは起動時に fatal 終了する（②経路の健全性確認）。
    # v0.1.5 以降、daemon 起動は明示のサブコマンド（引数なしは --help への誘導で exit 2）。
    #
    # 【ROAMION_NO_ENV_FILE=1 が要る理由（省略すると brew test がハングし、本番 agent が切れる）】
    #   agent は env が未設定のとき agent.env へフォールバックする（docs/WINDOWS.md §4.5）。
    #   この検査は「env 無し起動 → CENTRAL_URL の fatal」を成立条件にしているので、
    #   **agent.env を持つマシン（= `service install` 済みの利用者すべて）では fatal が出ず、
    #   バイナリが常駐して shell_output が返らない**。さらに本番 agent.env を読んで本番 central へ
    #   dial-out するため、CONTRACT §5 の「agent 二重接続は後勝ち」で稼働中の agent が切断される。
    #   同じ理由で build.sh / release.yml のスモークにも同じスイッチを付けてある。
    #   env -u も併せて要る: スイッチが止めるのは agent.env の読み込みだけで、
    #   CENTRAL_URL / AGENT_TOKEN が **環境変数として既に入っている**ケースは止まらない
    #   （常駐 agent 配下の shell から brew test を回すと env を継承している）。
    assert_match(/CENTRAL_URL/i,
                 shell_output("env -u CENTRAL_URL -u AGENT_TOKEN ROAMION_NO_ENV_FILE=1 " \
                              "#{bin}/roamion-agent daemon 2>&1", 1))
    # 引数なしは使い方を出して終わる（daemon を起動しない）。
    assert_match "roamion-agent --help", shell_output("#{bin}/roamion-agent 2>&1", 2)
    # service サブコマンドは env 無しでも動く（CENTRAL_URL fatal より前に dispatch される）。
    # 注意: `service status` の exit code は常駐の有無で 0/1 が変わるため exit code に依存しない
    #       （既に常駐登録済みの環境で `brew test` が落ちないようにする）。
    assert_match "roamion-agent service", shell_output("#{bin}/roamion-agent service --help 2>&1")
  end
end
