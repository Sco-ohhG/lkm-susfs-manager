// SPDX-License-Identifier: GPL-3.0-only
// SUSFS Manager WebUI（原生 JS，无构建）。仅经 lib/web/ctl.sh 与内核交互。
'use strict';
const MODDIR = '/data/adb/modules/susfs_manager';
const RULES = ['sus_path', 'sus_mount', 'sus_map', 'try_umount', 'hide_modules'];

function ksuExec(cmd, timeout = 90) {
  return new Promise((resolve, reject) => {
    if (typeof ksu !== 'undefined' && ksu.exec) {
      const cb = (rc, out, err) => rc === 0 ? resolve(out) : reject(new Error(err || out || `rc=${rc}`));
      ksu.exec(cmd, String(timeout), cb);
    } else {
      reject(new Error('KernelSU exec 不可用：请用支持 WebUI 的 root 管理器打开'));
    }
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

async function renderStatus() {
  try {
    const out = await ctl('status');
    $('status-out').textContent = out;
    const kv = Object.fromEntries(out.trim().split('\n').map((l) => l.split('=')));
    const warn = $('status-warn');
    if (kv.sus_path_local !== kv.sus_path_kernel) {
      warn.textContent = `注意：本地 sus_path 规则 ${kv.sus_path_local} 条，内核生效 ${kv.sus_path_kernel} 条，不一致`;
      warn.hidden = false;
    } else warn.hidden = true;
  } catch (e) { $('status-out').textContent = `错误：${e.message}`; }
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
