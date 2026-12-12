// Stub layanan ML Flask (`POST /api/predict`) dengan skor deterministik.
const http = require('node:http');

// Ambang batas sama dengan Flask/README: <20 Rendah, <45 Sedang, >=45 Tinggi.
function scoreFeatures(f) {
  let score = 8;
  if (f.HighBP === 1) score += 20;
  if (f.HighChol === 1) score += 15;
  if (f.BMI >= 30) score += 15;
  if (f.GenHlth >= 4) score += 10;
  if (f.DiffWalk === 1) score += 5;
  score = Math.min(score, 97);
  const prediction = score < 20 ? 'Rendah' : score < 45 ? 'Sedang' : 'Tinggi';
  return { score, prediction };
}

async function startMlStub() {
  const calls = [];
  let failStatus = null;

  const server = http.createServer((req, res) => {
    let raw = '';
    req.on('data', (chunk) => { raw += chunk; });
    req.on('end', () => {
      if (req.method !== 'POST' || req.url !== '/api/predict') {
        res.writeHead(404).end();
        return;
      }
      const body = JSON.parse(raw || '{}');
      calls.push(body);

      if (failStatus) {
        res.writeHead(failStatus, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ success: false, message: 'stub failure' }));
        return;
      }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ success: true, ...scoreFeatures(body.features) }));
    });
  });

  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

  return {
    url: `http://127.0.0.1:${server.address().port}`,
    calls,
    fail(status) { failStatus = status; },
    recover() { failStatus = null; },
    close: () => new Promise((resolve) => server.close(resolve)),
  };
}

module.exports = { startMlStub, scoreFeatures };
