# Claude Code + ローカルLLM 委譲構成

Claude Code を**司令塔**、ローカルの Qwen3.6-27B を**実装担当**として使う構成。  
設計・プランニング・レビューは Claude が行い、定型的な実作業をローカルモデルに委譲することでコスト削減と応答速度向上を狙う。

## アーキテクチャ

```
Claude Code（Anthropic API）  ← 司令塔
  ↓ MCP（@houtini/lm）
llama.cpp server（Docker, port 8080）
  ↓
Qwen3.6-27B Q4_K_M（RTX 4090）  ← 実装担当
```

### 役割分担

| Claude（司令塔） | Qwen3.6-27B（実装担当） |
|---|---|
| 設計・アーキテクチャ判断 | 関数・クラスの新規実装 |
| タスク分解・指示出し | テストコード生成 |
| ファイル読み書き | ボイラープレート作成 |
| エラー原因分析 | コミットメッセージ生成 |
| 成果物レビュー | フォーマット変換（JSON→YAML等） |

委譲は `@houtini/lm` MCP が自動で行うため、CLAUDE.md への記述は不要。

## 使用モデル

| 項目 | 内容 |
|---|---|
| モデル | Qwen3.6-27B Q4_K_M（~16.8GB） |
| SWE-bench Verified | 77.2%（前世代397B MoEを上回るコーディング性能） |
| コンテキスト | 262K（本構成では 32K で運用） |
| ライセンス | Apache 2.0 |

## 前提条件

- Windows 11
- Docker Desktop（WSL2バックエンド）
- NVIDIA RTX 4090（VRAM 24GB）・ドライバ最新
- Node.js v18 以上（`npx` が使えること）
- Claude Code CLI

## ファイル構成

```
.
├── compose.yml            # llama-server + download サービス定義
├── download_model.sh      # モデル取得スクリプト（Docker内で実行）
├── .mcp.json              # houtini-lm MCP 設定（project スコープ）
└── models/
    └── Qwen3.6-27B-Q4_K_M.gguf   # モデル本体（~16.8GB）
```

## セットアップ

### 1. モデルをダウンロード

```powershell
docker compose --profile tools run --rm download
```

Docker コンテナ内で `hf download` を実行し `models/` へ保存する。  
ホストの Python 環境には何もインストールされない。  
既にファイルが存在する場合はスキップされる。

### 2. llama-server を起動

```powershell
docker compose up -d
```

初回はモデル（16.8GB）をディスクから読み込むため起動に 30〜60 秒かかる。

起動確認：
```powershell
docker compose logs -f          # "model loaded" が出るまで待つ
nvidia-smi                      # VRAM ~20GB 使用中であることを確認
curl.exe http://localhost:8080/health   # {"status":"ok"} が返れば準備完了
```

### 3. MCP を承認（初回のみ）

`.mcp.json` はプロジェクトスコープのため、初回起動時に Claude Code が承認を求める。  
`claude` を実行してプロンプトに従い承認する。

承認後の確認：
```powershell
claude mcp list   # houtini-lm: ✓ Connected
```

## 使い方

```powershell
# サーバー起動
docker compose up -d

# サーバー停止
docker compose down

# ログ確認
docker compose logs -f

# モデル再ダウンロード（ファイルを削除してから）
Remove-Item models\Qwen3.6-27B-Q4_K_M.gguf
docker compose --profile tools run --rm download
```

## 注意事項

- **起動時間**: Windows ディスクから 16.8GB を読み込むため最初の起動は遅め。VRAM に載った後の推論速度はディスクと無関係（~46 tok/s）
- **WSL2**: Docker Desktop の管理用ディストリを使うため、ユーザーの Ubuntu ディストリには一切触れない
- **MCP スコープ**: `.mcp.json` はこのディレクトリ専用。他のプロジェクトには影響しない
- **houtini-lm の委譲**: llama-server が起動していない状態では MCP ツールが使えない。Claude Code 起動前に `docker compose up -d` を実行しておく

## Claude Code との連携使用例

本プロジェクトでは、MCP サーバー `houtini-lm` を介してローカル LLM（Qwen3.6-27B）と連携し、タスクを効率的に実行しています。以下に、実際にプロジェクトで実施した「テトリスゲーム作成」を例にした連携フローと、利用可能な MCP ツールの使い分けを示します。

### 連携フロー：テトリスゲーム作成の実例

1. **① Claude がタスクを受け取る**  
   ユーザーから「HTML 単体で動くテトリスゲームを `src/` 配下に作成して」という指示を受領。Claude は全体設計を担い、コード生成をローカル LLM に委譲する判断を下す。

2. **② ローカル LLM への委譲（ツール呼び出し）**  
   Claude は `mcp__houtini-lm__chat` を呼び出し、実装プロンプトを投げる。
   ```text
   プロンプト例:
   "Create a complete, self-contained single HTML file for a Tetris game.
   Requirements: 7 tetrominoes, 10×20 grid, ghost piece, score/level/lines display,
   next piece preview, dark theme. Output ONLY the complete HTML file content."
   ```

3. **③ 応答の不整合を Claude が修正**  
   コンテキスト長の都合でローカル LLM の応答が2回に分割され、各応答間で座標構造（`piece.pos` vs `piece.x/y`）や関数シグネチャに不整合が生じた。Claude が差分を特定し、一貫した構造に統合した。

4. **④ ファイル書き出し**  
   修正が完了したコードを Claude が `src/tetris.html` として書き出し、完成品を出力する。

### MCP ツール（houtini-lm）の使い分け

| ツール名 | 用途 | 特徴 | 推奨シーン |
| :--- | :--- | :--- | :--- |
| `discover` | ローカル LLM のオンライン確認・モデル情報取得 | 軽量、1秒以内に応答 | 環境初期化時、接続確認時 |
| `chat` | 汎用タスク（説明・要約・ブレインストーミング・翻訳） | 自由な対話形式、温度調整可 | 設計検討、ドキュメント生成、コード生成 |
| `code_task` | コード特化タスク | `temperature=0.2` 固定、コードレビュー用システムプロンプト内蔵 | バグ修正、テスト生成、型定義追加 |
| `code_task_files` | ファイルを直接渡してのコードタスク | 既存ファイルの内容をコンテキストとして自動付与 | 既存コードの改修、ファイル間依存のある実装 |

> **運用ヒント**: ローカルモデルはコンテキスト長制限で応答が途中で切れる場合がある。Claude が「続きを生成→不整合を修正→ファイルに書き出す」という**委譲→検証→修正**のループを担うことで出力品質を安定させている。

### ローカル LLM の応答品質：実測レポート

#### テトリス実装（コード生成）

| 回 | 内容 | 結果 |
|---|---|---|
| 1回目 | HTML/CSS/JS 全体を依頼 | `draw()` 途中でぶつ切り（soft timeout）|
| 2回目 | `draw()` 以降の続きを依頼 | 完走したが1回目と構造が不整合 |

**初回 TTFT が 236 秒**（モデルの温まり待ち）。2回目以降は 43.9 tok/s で安定。

2回の応答間で生じた不整合：

- `piece.pos.x/y`（1回目）vs `piece.x/y`（2回目）
- `collide(p)` vs `collide(board, piece)` のシグネチャ違い
- `nextType`（文字列）vs `nextPiece`（未定義オブジェクト）
- `move(dir)` / `drop()` で定義済みの処理を `moveLeft()` / `moveRight()` / `moveDown()` という存在しない関数で呼び出し

→ Claude が差分を特定し、`piece.pos` 構造に統一して修正した。

#### README 執筆（日本語文章生成）

- 構成・日本語ともに自然で、ほぼそのまま使える品質
- 指示していない「委譲→検証→修正ループ」という表現を自律的にまとめた
- ただしフロー ③ の不整合内容を「座標計算のオフセットミスや行消去後の落下処理の不整合」と**事実と異なる説明で捏造**した

→ **文章生成品質は高いが、知らない事実を尤もらしく作り上げる**典型的なハルシネーションが発生。Claude によるファクトチェックが必須。

#### 総評

| 項目 | 評価 |
|---|---|
| コードの「塊」生成 | 十分なクオリティ |
| 複数回にまたがる整合性 | 崩れやすい（文脈が途切れる）|
| 文章・説明生成 | 流暢で自然 |
| 事実の正確性 | ハルシネーションに注意 |

「**生成はローカル LLM、整合性チェック・ファクトチェック・修正は Claude**」という役割分担がこの構成の本質。
