// Constant load during a rolling update / rollback of dv-aibol-amantai-8254-app.
// Fails (exit code 99) if even ONE request fails: threshold http_req_failed rate==0.
// Counts which app version answered (/info), so the switch between versions is visible.
// Run with ops/load.sh rollout   (env DURATION, RATE, VERSIONS="0.1.0,0.1.1")
import http from 'k6/http';
import { check } from 'k6';
import { Counter } from 'k6/metrics';

const BASE = __ENV.BASE_URL;
const versions = new Counter('answered_by_version');
const expected = (__ENV.VERSIONS || '0.1.0,0.1.1').split(',');

const thresholds = { http_req_failed: ['rate==0'], checks: ['rate==1'] };
for (const v of expected) thresholds[`answered_by_version{version:${v}}`] = ['count>=0'];

export const options = {
  scenarios: {
    steady: {
      executor: 'constant-arrival-rate',
      rate: Number(__ENV.RATE || 20),
      timeUnit: '1s',
      duration: __ENV.DURATION || '3m',
      preAllocatedVUs: 20,
      maxVUs: 60,
    },
  },
  thresholds,
};

export default function () {
  const info = http.get(`${BASE}/info`, { tags: { name: 'GET /info' } });
  const ok = check(info, { 'info 200': (x) => x.status === 200 });
  if (ok) versions.add(1, { version: info.json('version') });
  const list = http.get(`${BASE}/api/booths?limit=5`, { tags: { name: 'GET /api/booths' } });
  check(list, { 'booths 200': (x) => x.status === 200 });
}
