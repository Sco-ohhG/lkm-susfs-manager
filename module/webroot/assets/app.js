// SPDX-License-Identifier: GPL-3.0-only
// SUSFS Manager WebUI（原生 JS，无构建）。仅经 lib/web/ctl.sh 与内核交互。
'use strict';
const MODDIR = '/data/adb/modules/susfs_manager';
const RULES = ['sus_path', 'sus_mount', 'sus_map', 'try_umount', 'hide_modules'];

let _cbSeq = 0;
// 双协议封装：
// A) SukiSU/KernelSU 系回调式：exec(cmd, optionsJson, 全局回调名)，回调 (code, stdout, stderr)。
//    回调必须按全局名传字符串——传函数对象会让 Java 桥抛
//    "Java exception was raised during method invocation"。
// B) Promise 式：await ksu.exec(cmd) → string 或 {errno, stdout, stderr}。
function ksuExec(cmd, timeoutSec = 90) {
  return new Promise((resolve, reject) => {
    if (typeof ksu === 'undefined' || typeof ksu.exec !== 'function') {
      reject(new Error('KernelSU exec 不可用：请用支持 WebUI 的 root 管理器打开'));
      return;
    }
    // 单次调用双协议：exec(cmd, '{}', 全局回调名)
    const name = 'susfs_cb_' + Date.now() + '_' + (_cbSeq++);
    let done = false;
    const finish = (fn, val) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      try { delete window[name]; } catch (_) {}
      fn(val);
    };
    const timer = setTimeout(() => finish(reject, new Error(`命令超时（${timeoutSec} 秒）`)), timeoutSec * 1000);
    window[name] = (code, out, err) => {
      if (Number(code) === 0) finish(resolve, String(out ?? ''));
      else finish(reject, new Error(String(err || out || `rc=${code}`)));
    };
    // 依官方 WebViewInterface.kt 的三个重载逐级降级：
    //   exec(cmd, options, callbackName) → exec(cmd, callbackName) → exec(cmd)（同步返回 stdout 字符串）
    let r;
    try {
      r = ksu.exec(cmd, '{}', name);
    } catch (_) {
      try {
        r = ksu.exec(cmd, name);   // 2 参重载：回调协议在途
        if (r !== undefined && r !== null) return;   // 不该有返回值，防御
        return;
      } catch (_) {
        try { r = ksu.exec(cmd); } catch (e2) {
          finish(reject, new Error('exec 调用失败：' + ((e2 && e2.message) || e2)));
          return;
        }
      }
    }
    if (r && typeof r.then === 'function') {
      r.then((res) => {
        if (res && typeof res === 'object' && 'errno' in res) {
          if (Number(res.errno) === 0) finish(resolve, String(res.stdout ?? ''));
          else finish(reject, new Error(String(res.stderr || res.stdout || `rc=${res.errno}`)));
        } else finish(resolve, String(res ?? ''));
      }, (e) => finish(reject, new Error(String((e && e.message) || e))));
    } else if (r !== undefined && r !== null) {
      // 单参重载：同步返回 stdout 字符串
      finish(resolve, String(r));
    }
    // r 为 undefined：回调协议已在途，由 window[name] 收尾
  });
}
const ctl = (sub) => ksuExec(`sh ${MODDIR}/lib/web/ctl.sh ${sub}`);

function toast(msg, bad) {
  const t = document.getElementById('toast');
  t.textContent = msg;
  t.className = bad ? 'bad' : '';
  t.hidden = false;
  setTimeout(() => { t.hidden = true; }, 3000);
}
const $ = (id) => document.getElementById(id);

let _rendering = false;
async function renderStatus() {
  if (_rendering) return;
  _rendering = true;
  try {
    const out = await ctl('status');
    const kv = Object.fromEntries(out.trim().split('\n').map((l) => l.split('=')));
    const nice = {
      kmi: '内核 KMI', lkm_kind: 'LKM 来源', bin: 'ksu_susfs', bin_ok: 'CLI 可用',
      proc_ready: '内核接口', sus_path_local: '本地规则数', sus_path_kernel: '内核生效数',
      apply_fails: '应用失败数', boot_guard: '开机守卫', pid_guard_: 'PID Guard', timing_safe: '低延迟档位',
    };
    const kindZh = { lkm: '独立内核模块', builtin: '内核内置', none: '未加载' };
    const guardZh = { pending: '上次启动未完成', clear: '正常' };
    let html = Object.entries(kv).map(([k, v]) => {
      const label = Object.keys(nice).find((p) => k.startsWith(p));
      let val = v;
      if (k === 'lkm_kind') val = kindZh[v] || v;
      if (k === 'boot_guard') val = guardZh[v] || v;
      if (k === 'pid_guard_result') val = { recovered: '已自动重置（正常）', loaded: '运行中', failed: '加载失败', ko_missing: '缺少内核模块' }[v] || v;
      if (k === 'bin_ok' || k === 'proc_ready') val = v === '1' ? '✓' : '✗';
      return `<div class="kv"><span class="k">${label || k}</span><span class="v">${val}</span></div>`;
    }).join('');
    $('status-out').innerHTML = html;
    const warn = $('status-warn');
    if (Number(kv.sus_path_local) !== Number(kv.sus_path_kernel)) {
      warn.textContent = `注意：本地 ${kv.sus_path_local} 条 / 内核生效 ${kv.sus_path_kernel} 条，低延迟剪枝或旧规则残留所致，点"保存并应用"同步`;
      warn.hidden = false;
    } else warn.hidden = true;
  } catch (e) { $('status-out').textContent = `错误：${e.message}`; }
  finally { _rendering = false; }
}

async function loadEditors() {
  // bundle 为外层 base64，需经 shell 解码
  const plain = await ksuExec(`sh ${MODDIR}/lib/web/ctl.sh get_bundle | base64 -d`);
  const segs = plain.trim().split('|').map((s) => {
    const i = s.indexOf(':');
    const len = Number(s.slice(0, i));
    if (!Number.isFinite(len) || len < 0) throw new Error('bundle 段格式错误');
    const b64 = s.slice(i + 1);
    if (b64.length !== len) throw new Error(`bundle 段长度不匹配（声明 ${len}，实际 ${b64.length}）`);
    return decodeURIComponent(escape(atob(b64.slice(0, len))));
  });
  if (segs.length !== 7) throw new Error(`bundle 段数异常（期望 7，实际 ${segs.length}）`);
  // 段序：config.ini sus_path sus_mount sus_map try_umount hide_modules pid_guard
  const cfgKv = Object.fromEntries(segs[0].split('\n').filter((l) => l.includes('=') && !l.startsWith('#'))
    .map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
  $('c-avc_spoof').checked = cfgKv.avc_spoof === '1';
  $('c-spoof_uname').checked = cfgKv.spoof_uname === '1';
  $('i-uname_release').value = cfgKv.spoof_uname_release || '';
  $('i-watchdog').value = cfgKv.watchdog_minutes || '0';
  RULES.forEach((r, i) => { $(`e-${r}`).value = segs[i + 1]; });
}

async function saveBundle() {
  try {
    const enc = (s) => btoa(unescape(encodeURIComponent(s)));
    const segsDec = (b) => decodeURIComponent(escape(atob(b)));
    const cfgNow = await ksuExec(`cat ${MODDIR}/config/config.ini`);
    const cfg = cfgNow.split('\n').map((l) => {
      const k = l.split('=')[0];
      if (k === 'avc_spoof') return `avc_spoof=${$('c-avc_spoof').checked ? 1 : 0}`;
      if (k === 'spoof_uname') return `spoof_uname=${$('c-spoof_uname').checked ? 1 : 0}`;
      if (k === 'spoof_uname_release') return `spoof_uname_release=${$('i-uname_release').value}`;
      if (k === 'watchdog_minutes') return `watchdog_minutes=${$('i-watchdog').value}`;
      return l;
    }).join('\n');
    const segs = [cfg, ...RULES.map((r) => $(`e-${r}`).value), ''];
    const inner = segs.map((s) => { const b = enc(s); return `${b.length}:${b}`; }).join('|');
    const outer = enc(inner);
    await ctl(`set_bundle ${outer}`);
    await ctl('apply');
    toast('已保存并应用');
    ctl('rb_ok').catch(() => {});
renderStatus();
  } catch (e) { toast(`失败：${e.message}`, true); }
}

async function showLog(which) {
  try { $('log-out').textContent = await ctl(`logs ${which} 100`); }
  catch (e) { $('log-out').textContent = `（无日志）${e.message}`; }
}

document.querySelectorAll('header nav button').forEach((b) => b.addEventListener('click', () => {
  document.querySelectorAll('header nav button').forEach((x) => x.classList.remove('on'));
  b.classList.add('on');
  document.querySelectorAll('main section').forEach((s) => { s.hidden = s.id !== `tab-${b.dataset.tab}`; });
  if (b.dataset.tab === 'status') renderStatus();
  if (b.dataset.tab === 'rules') loadEditors();
}));

$('btn-refresh').addEventListener('click', renderStatus);
$('btn-save').addEventListener('click', saveBundle);
$('btn-spoof-save').addEventListener('click', saveBundle);
$('btn-doctor').addEventListener('click', () => ctl('doctor').then((o) => { $('log-out').textContent = o; }));
document.querySelectorAll('[data-log]').forEach((b) => b.addEventListener('click', () => showLog(b.dataset.log)));
$('btn-purge').addEventListener('click', async () => {
  if (!confirm('将清空内核中全部五域规则（含其它来源的历史规则），确认？')) return;
  try { await ctl('purge_rules'); await ctl('apply'); toast('内核规则已清空并重新应用'); renderStatus(); }
  catch (e) { toast(`失败：${e.message}`, true); }
});
$('btn-preset').addEventListener('click', async () => {
  const sel = $('preset-sel');
  if (!sel.value) return;
  const ta = $(`e-${sel.value}`);
  const preset = await ctl('preset_paths');
  const cur = ta.value.split('\n').filter((x) => x.trim());
  const add = preset.split('\n').filter((x) => x.trim() && !cur.includes(x));
  ta.value = cur.concat(add).join('\n');
});
// 预设下拉填充
ctl('preset_paths').catch(() => '').then((p) => {
  if (!p) return;
  ['sus_path', 'sus_mount'].forEach((r) => {
    const o = document.createElement('option');
    o.value = r; o.textContent = r;
    $('preset-sel').appendChild(o);
  });
});
renderStatus();
