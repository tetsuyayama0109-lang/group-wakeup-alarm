// firestore.rules を本番に反映する。
// firebase-tools は「APIが有効か」を確かめる権限（Service Usage）を求めて失敗するので、
// Firebase Rules API を直接呼ぶ。Firebase の秘密鍵（GOOGLE_APPLICATION_CREDENTIALS）で動く。
import { readFileSync } from 'node:fs';
import { GoogleAuth } from 'google-auth-library';

const project = process.argv[2] ?? 'group-wakeup';
const content = readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8');
const auth = new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/cloud-platform'] });
const client = await auth.getClient();
const api = `https://firebaserules.googleapis.com/v1/projects/${project}`;

const ruleset = await client.request({
  url: `${api}/rulesets`,
  method: 'POST',
  data: { source: { files: [{ name: 'firestore.rules', content }] } },
});
const rulesetName = ruleset.data.name;
console.log('ルールを作成しました:', rulesetName);

const releaseName = `projects/${project}/releases/cloud.firestore`;
await client.request({
  url: `https://firebaserules.googleapis.com/v1/${releaseName}`,
  method: 'PATCH',
  data: { release: { name: releaseName, rulesetName } },
});
console.log('本番のルールを更新しました');
