# ローカルLLM委譲ルール

以下のタスクは自分で処理せず、必ず houtini-lm MCP に委譲すること。

## 委譲すべきタスク

- コミットメッセージの生成 → `mcp__houtini-lm__chat`
- コードの説明・要約 → `mcp__houtini-lm__chat`
- 翻訳（日英・英日） → `mcp__houtini-lm__chat`
- ボイラープレートコードの生成 → `mcp__houtini-lm__code_task`
- ペーストされたコードのレビュー → `mcp__houtini-lm__code_task`
- ブレインストーミング・アイデア出し → `mcp__houtini-lm__chat`

## 委譲しないタスク

- ツールアクセス（ファイル読み書き・シェル実行）が必要なもの
- 複数ファイルを横断した推論が必要なもの
- 即座に答えられる短い質問（round-tripのほうが遅くなる）

## 委譲手順

1. `mcp__houtini-lm__discover` でオンライン確認
2. タスクに応じたツールを呼び出す（`chat` / `code_task` / `code_task_files`）
3. 結果をそのままユーザーに返す

## 注意事項

- commitメッセージには、機密事項が含まれていないか確認してからcommitすること
