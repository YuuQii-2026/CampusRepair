const path = require('path');
const config = require('../config');

// 无视觉服务时保留本地规则，保证内网开发、离线测试和模型超时场景仍可提交。
const TEXT_RULES = [
  { category: '水电', words: ['漏水', '水龙头', '水管', '马桶', '下水', '热水', '淋浴', '停水', '没水', '跳闸', '断电', '插座', '漏电', '停电', '电路', '堵'] },
  { category: '照明', words: ['灯', '照明', '不亮', '闪烁', '开关'] },
  { category: '门窗', words: ['门', '窗', '锁', '合页', '玻璃', '纱窗', '把手', '钥匙'] },
  { category: '家具', words: ['床', '桌', '椅', '柜', '抽屉', '板凳', '家具'] },
  { category: '网络', words: ['网', 'wifi', 'wi-fi', '路由', '宽带', '信号'] },
  { category: '空调', words: ['空调', '制冷', '制热', '遥控', '滤网', '风扇', '外机'] },
];

const FILE_HINTS = [
  { category: '水电', words: ['water', 'pipe', 'tap', 'faucet', 'toilet', 'socket'] },
  { category: '照明', words: ['light', 'lamp', 'bulb'] },
  { category: '门窗', words: ['door', 'window', 'lock'] },
  { category: '家具', words: ['desk', 'chair', 'bed', 'table', 'cabinet'] },
  { category: '网络', words: ['wifi', 'router', 'network', 'cable'] },
  { category: '空调', words: ['aircon', 'conditioner'] },
];

function score(text, rules, weight) {
  const result = new Map();
  for (const rule of rules) {
    let hits = 0;
    for (const word of rule.words) {
      if (text.includes(word)) hits += 1;
    }
    if (hits > 0) result.set(rule.category, hits * weight);
  }
  return result;
}

function classify({ text = '', fileNames = [] } = {}) {
  const content = String(text).toLowerCase();
  const names = fileNames.map((f) => path.basename(String(f)).toLowerCase()).join(' ');
  const scores = score(content, TEXT_RULES, 1);
  for (const [category, s] of score(names, FILE_HINTS, 0.5)) {
    scores.set(category, (scores.get(category) || 0) + s);
  }

  let best = null;
  for (const [category, s] of scores) {
    if (!best || s > best.score) best = { category, score: s };
  }
  const summary = String(text).trim().slice(0, 160) || '未提供文字描述，待人工确认';
  if (!best) return { category: '其他', confidence: 0.2, source: 'keyword-rule', imageAnalyzed: false, summary };

  const confidence = Math.min(0.9, 0.45 + best.score * 0.15);
  return {
    category: best.category,
    confidence: Number(confidence.toFixed(2)),
    source: 'keyword-rule',
    imageAnalyzed: false,
    summary,
  };
}

function dataUrl(file) {
  const mime = file.mimetype || 'image/jpeg';
  return `data:${mime};base64,${file.buffer.toString('base64')}`;
}

function parseVisionContent(content) {
  const raw = String(content || '').trim();
  const jsonMatch = raw.match(/\{[\s\S]*\}/);
  if (jsonMatch) {
    try {
      const parsed = JSON.parse(jsonMatch[0]);
      if (config.categories.includes(parsed.category)) {
        const confidence = Number(parsed.confidence);
        return {
          category: parsed.category,
          confidence: Number.isFinite(confidence) ? Math.max(0, Math.min(1, confidence)) : 0.65,
          source: 'vision-model',
          imageAnalyzed: true,
          summary: String(parsed.summary || '').trim().slice(0, 240) || '已完成现场照片分析，请结合现场情况核对。',
        };
      }
    } catch (_) {
      // 继续按文本匹配模型返回内容。
    }
  }
  const category = config.categories.find((item) => raw.includes(item));
  return category
    ? { category, confidence: 0.6, source: 'vision-model', imageAnalyzed: true, summary: raw.slice(0, 240) }
    : null;
}

async function classifyWithImages({ text = '', fileNames = [], files = [] } = {}) {
  const fallback = classify({ text, fileNames });
  if (!config.vision.apiUrl || !config.vision.apiKey || !files.length) return fallback;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), config.vision.timeoutMs);
  try {
    const content = [
      {
        type: 'text',
        text: `请根据报修描述和现场照片，完成维修工单的初步判断。类别只能从：${config.categories.join('、')} 中选择一个。请只返回 JSON：{"category":"类别","confidence":0到1之间的小数,"summary":"不超过80字的现场现象摘要"}。不要编造照片中看不到的细节。报修描述：${String(text).slice(0, 500)}`,
      },
      ...files.slice(0, 3).map((file) => ({ type: 'image_url', image_url: { url: dataUrl(file), detail: 'low' } })),
    ];
    const headers = { 'content-type': 'application/json' };
    if (config.vision.apiKey) headers.authorization = `Bearer ${config.vision.apiKey}`;
    const response = await fetch(config.vision.apiUrl, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        model: config.vision.model,
        temperature: 0,
        max_tokens: 240,
        thinking: { type: 'disabled' },
        response_format: { type: 'json_object' },
        messages: [{ role: 'user', content }],
      }),
      signal: controller.signal,
    });
    if (!response.ok) throw new Error(`vision http ${response.status}`);
    const body = await response.json();
    const result = parseVisionContent(body?.choices?.[0]?.message?.content);
    return result || fallback;
  } catch (_) {
    return fallback;
  } finally {
    clearTimeout(timer);
  }
}

module.exports = { classify, classifyWithImages };
