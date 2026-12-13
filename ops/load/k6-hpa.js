// HPA demo load for dv-aibol-amantai-8254 (variant: HPA CPU target 60%).
// Through the public URL (Traefik Ingress). Step 1: 10 users, step 2: 30 users, then down.
// Run with ops/load.sh hpa
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL;

export const options = {
  stages: [
    { duration: '30s', target: 10 },  // ramp to 10 virtual users
    { duration: '2m', target: 10 },   // hold 10
    { duration: '30s', target: 30 },  // raise to 30
    { duration: '3m', target: 30 },   // hold 30: HPA should scale out
    { duration: '30s', target: 0 },   // ramp down: HPA scales in after its stabilization window
  ],
  thresholds: { http_req_failed: ['rate<0.01'] },
};

export default function () {
  const r = http.get(`${BASE}/api/booths?limit=20`, { tags: { name: 'GET /api/booths' } });
  check(r, { 'status 200': (x) => x.status === 200 });
  sleep(0.05);
}
