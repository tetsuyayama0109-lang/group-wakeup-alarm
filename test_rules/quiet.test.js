// 寝ている時間に声を急に流さないための判定のテスト。
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const { isQuiet } = createRequire(import.meta.url)('../functions/quiet.js');
const jst = (s) => Date.parse(`${s}+09:00`);
const at7 = 7 * 60;

test('起きる時刻の8時間前から起きる時刻までは流さない', () => {
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-02T22:59:00')), false);
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-02T23:00:00')), true);
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-03T03:00:00')), true);
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-03T06:59:00')), true);
});

test('起きる時刻を過ぎたら、起こすために流す', () => {
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-03T07:00:00')), false);
  assert.equal(isQuiet(at7, null, 540, jst('2027-01-03T12:00:00')), false);
});

test('早く起きて「起きた」を押していれば流す。前の日の「起きた」は数えない', () => {
  const now = jst('2027-01-03T06:30:00');
  assert.equal(isQuiet(at7, jst('2027-01-03T06:10:00'), 540, now), false);
  assert.equal(isQuiet(at7, jst('2027-01-02T07:00:00'), 540, now), true);
});

test('その人の時計で決める', () => {
  // 日本の15時は、ニューヨークの1時
  const now = jst('2027-01-03T15:00:00');
  assert.equal(isQuiet(at7, null, 540, now), false);
  assert.equal(isQuiet(at7, null, -300, now), true);
});
