#!/usr/bin/env bash
# 校验 metrics 生成的 SVG。
# lowlighter/metrics 在插件失败时不会让工作流报错，而是把错误占位
# (<div class="field error">) 直接渲染进卡片，所以必须显式检查，
# 否则卡片会长期显示 "Unexpected error"，而 CI 依旧是绿色的。
set -euo pipefail

svg="${1:?usage: check-metrics-card.sh <github-xxx.svg>}"
api="https://api.github.com/repos/${GITHUB_REPOSITORY}/contents/${svg}?ref=${GITHUB_REF_NAME}"

content="$(curl -fsSL \
  -H "Authorization: Bearer ${GITHUB_TOKEN}" \
  -H "Accept: application/vnd.github.raw+json" \
  "$api")"

if [ -z "${content}" ]; then
  echo "::error title=卡片缺失::无法读取 ${svg}（分支 ${GITHUB_REF_NAME}）"
  exit 1
fi

errors=$(grep -c 'class="field error"' <<<"${content}" || true)
messages=$(grep -oE '(Unexpected error|API error: [0-9]+[^<]*|Failed to [a-z ]+|Width: 0)' <<<"${content}" | sort -u | paste -sd ';' - || true)

if [ "${errors}" -gt 0 ] || [ -n "${messages}" ]; then
  echo "::error title=卡片包含插件错误::${svg} 出现 ${errors} 个错误占位（${messages:-无匹配文案}）。请检查对应插件使用的 token / secret 是否失效。"
  exit 1
fi

echo "OK: ${svg} 未包含错误占位"
