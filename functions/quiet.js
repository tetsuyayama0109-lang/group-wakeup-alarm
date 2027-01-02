// 寝ている時間か（声を急に流さず、通知だけにする時間）。起きる時刻の8時間前から、起きる時刻まで。
// すでに「起きた」を押していれば、寝ている時間にしない。起きる時刻を過ぎたら、起こすために流す。
const QUIET_MINUTES = 8 * 60;

/**
 * @param {number} plannedMinute 起きる時刻（その人の時計で、0:00からの分）
 * @param {number|null} wokeAtMs 最後に「起きた」を押した時刻
 * @param {number} utcOffset その人の時計と世界標準時の差（分）。日本は 540
 * @param {number} nowMs いまの時刻
 */
function isQuiet(plannedMinute, wokeAtMs, utcOffset, nowMs) {
  if (!Number.isInteger(plannedMinute)) return false;
  if (wokeAtMs && nowMs - wokeAtMs < QUIET_MINUTES * 60000) return false;
  const local = Math.floor(nowMs / 60000) + utcOffset;
  const until = (((plannedMinute - local) % 1440) + 1440) % 1440;
  return until > 0 && until <= QUIET_MINUTES;
}

module.exports = { isQuiet };
