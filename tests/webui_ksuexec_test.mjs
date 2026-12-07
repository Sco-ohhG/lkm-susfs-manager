// ksuExec 协议回归测试（node 运行）：
// 1. 回调式管理器：exec(cmd, optionsJson, 全局回调名字符串)，回调 (code, stdout, stderr)
// 2. Promise 式管理器：await exec(cmd) → string 或 {errno,stdout,stderr}
// 3. 不应向 Java 桥传函数对象（否则触发 "Java exception..."）
import { readFileSync } from 'node:fs';
import assert from 'node:assert';

const src = readFileSync(new URL('../module/webroot/assets/app.js', import.meta.url), 'utf8');
const m = src.match(/let _cbSeq[\s\S]*?\n}\n/);
assert(m, 'ksuExec 函数未找到');
const ksuExec = new Function('ksu', 'window', 'setTimeout', 'clearTimeout', `
  ${m[0]}
  return ksuExec;
`);

const tick = () => new Promise((r) => setTimeout(r, 5));

// 回调式：按全局名回调
{
  const captured = [];
  const ksu = { exec: (cmd, opts, cbName) => { captured.push([cmd, opts, cbName]); } };
  const win = {};
  const p = ksuExec.call(null, ksu, win, () => {}, () => {})('echo hi');
  await tick();
  assert.strictEqual(captured.length, 1, 'exec 被调用');
  const [cmd, opts, cbName] = captured[0];
  assert.strictEqual(cmd, 'echo hi');
  assert.strictEqual(opts, '{}', '第二参应为 options JSON');
  assert.strictEqual(typeof cbName, 'string', '第三参应为全局回调名字符串，不是函数对象');
  assert.strictEqual(typeof win[cbName], 'function', '全局回调已挂载');
  win[cbName](0, 'hello', '');
  assert.strictEqual(await p, 'hello');
}
// 回调式：非零 code 拒绝
{
  const ksu = { exec: (c, o, n) => {} };
  const win = {};
  const p = ksuExec.call(null, ksu, win, () => {}, () => {})('bad');
  await tick();
  // 找到刚挂载的回调
  const name = Object.keys(win)[0];
  win[name](1, 'out', 'err:boom');
  await assert.rejects(p, /err:boom/);
}
// Promise 式：返回字符串
{
  const ksu = { exec: async (cmd) => 'ok-' + cmd };
  const out = await ksuExec.call(null, ksu, {}, () => {}, () => {})('x');
  assert.strictEqual(out, 'ok-x');
}
// Promise 式：返回 {errno,stdout,stderr}
{
  const ksu = { exec: async () => ({ errno: 1, stdout: '', stderr: 'fail! ' }) };
  await assert.rejects(ksuExec.call(null, ksu, {}, () => {}, () => {})('x'), /fail!/);
}
// 3 参抛异常 → 降级官方 2 参重载 exec(cmd, callbackFunc)
{
  const calls = [];
  const ksu = { exec: (cmd, a, b) => {
    calls.push([cmd, a, b]);
    if (b !== undefined) throw new TypeError('bad arity(3)');
    if (typeof a === 'string') throw new TypeError('bad arity(2)');
    return Promise.resolve('sync-string');   // 1 参重载：同步返回 stdout
  } };
  const out = await ksuExec.call(null, ksu, {}, () => {}, () => {})('x');
  assert.strictEqual(out, 'sync-string', '1 参同步返回直接 resolve');
  assert.strictEqual(calls.length, 3, '3参→2参→1参 逐级降级');
  assert.strictEqual(calls[1][1].length > 0 && typeof calls[1][1] === 'string', true, '2 参走全局回调名');
}
// 无 ksu
{
  await assert.rejects(ksuExec.call(null, undefined, {}, () => {}, () => {})('x'), /不可用/);
}
console.log('webui ksuExec 协议测试通过');
