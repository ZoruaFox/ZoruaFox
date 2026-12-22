#!/usr/bin/env bash
# 校验四张 metrics 卡片。
#
# lowlighter/metrics 在插件失败时不会让工作流失败，而是把错误占位
# (<div class="field error">) 直接画进 SVG；因此“CI 全绿”并不代表卡片正常。
# 这里做两件事：
#   1) 检查卡片里是否残留错误占位；
#   2) 检查卡片最后提交时间，避免某张卡片连续多周没有更新而无人察觉。
set -uo pipefail

# 卡片超过该天数没有更新即视为异常（正常调度周期为 7 天）
MAX_AGE_DAYS="${MAX_AGE_DAYS:-8}"
SVGS=(github-basic.svg github-repos.svg github-languages.svg github-ysdag.svg github-steam.svg)
api="https://api.github.com/repos/${GITHUB_REPOSITORY}"
now=$(date -u +%s)
failed=0

CARDS_REF="${CARDS_REF:-main}"

for svg in "${SVGS[@]}"; do
  # 卡片产物在 CARDS_REF（默认 output）分支，脚本本身在 main，所以内容走 Contents API
  content="$(curl -fsS ${GITHUB_TOKEN:+-H "Authorization: Bearer ${GITHUB_TOKEN}"} \
    -H "Accept: application/vnd.github.raw+json" \
    "${api}/contents/${svg}?ref=${CARDS_REF}")"

  if [ -z "${content}" ]; then
    echo "::error title=卡片缺失::${CARDS_REF} 分支上读不到 ${svg}"
    failed=1
    continue
  fi

  errors=$(grep -c 'class="field error"' <<<"$content" || true)
  messages=$(grep -oE '(Unexpected error|API error: [0-9]+[^<]*|Lighthouse returned error: [A-Z_]+)' <<<"$content" | sort -u | paste -sd '; ' - || true)
  # 用 API 取该文件最后一次提交时间：浅克隆里 git log 只能看到一个提交
  last=$(curl -fsS ${GITHUB_TOKEN:+-H "Authorization: Bearer ${GITHUB_TOKEN}"} \
    "${api}/commits?path=${svg}&sha=${CARDS_REF:-main}&per_page=1" \
    | grep -oE '"date" *: *"[^"]+"' | head -1 | sed -E 's/.*"([^"]+)"$/\1/' || true)
  age_days=""
  if [ -n "$last" ]; then
    age_days=$(( (now - $(date -ud "$last" +%s)) / 86400 ))
  fi

  if [ "${errors:-0}" -gt 0 ] || [ -n "${messages}" ]; then
    echo "::error title=卡片包含插件错误::${svg} 有 ${errors:-0} 个错误占位（${messages:-无匹配文案}），上次更新 ${last:-未知}。请检查对应插件使用的 token / secret。"
    failed=1
  elif [ -n "$age_days" ] && [ "$age_days" -gt "$MAX_AGE_DAYS" ]; then
    echo "::warning title=卡片疑似停更::${svg} 已 ${age_days} 天未更新（上次 ${last}），请确认渲染作业是否长期失败。"
  elif [ -z "$age_days" ]; then
    echo "::warning title=无法判断卡片时效::${svg} 未能取到最后提交时间，请手动确认。"
  else
    echo "OK: ${svg} 无错误占位，上次更新 ${last}"
  fi
done

exit "$failed"
