// best-bags: a small shop API for the EKS Foundations observability lab (the course's demo app).
//   metrics  prom-client: Node.js default metrics, product_views (counter), http_request_duration_seconds (histogram)
//            on /metrics, scraped by the Prometheus agent -> Amazon Managed Service for Prometheus
//   traces   OpenTelemetry (tracing.js) -> OpenTelemetry Collector -> Tempo; custom spans for the inventory and
//            payment calls
//   logs     winston, one JSON line per event on stdout with trace_id / span_id -> Collector -> Loki
const express = require('express');
const promClient = require('prom-client');
const winston = require('winston');
const otel = require('@opentelemetry/api');

const SERVICE = process.env.OTEL_SERVICE_NAME || 'best-bags';
const tracer = otel.trace.getTracer(SERVICE);

// ---------------------------------------------------------------- logs (JSON, with the active trace)
const traceFields = winston.format((info) => {
  const span = otel.trace.getSpan(otel.context.active());
  if (span) {
    const c = span.spanContext();
    info.trace_id = c.traceId;
    info.span_id = c.spanId;
  }
  return info;
});
const logger = winston.createLogger({
  level: 'info',
  defaultMeta: { service: SERVICE },
  format: winston.format.combine(traceFields(), winston.format.timestamp(), winston.format.json()),
  transports: [new winston.transports.Console()],
});

// ---------------------------------------------------------------- metrics
const register = promClient.register;
promClient.collectDefaultMetrics({ register, labels: { service: SERVICE } });
const productViews = new promClient.Counter({
  name: 'product_views', help: 'Counts the number of times a product is viewed',
  labelNames: ['product_id', 'product_name', 'product_price'],
});
const orders = new promClient.Counter({ name: 'orders_total', help: 'Orders placed', labelNames: ['status'] });
const duration = new promClient.Histogram({
  name: 'http_request_duration_seconds', help: 'HTTP request duration', labelNames: ['method', 'route', 'status'],
  buckets: [0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5],
});

// ---------------------------------------------------------------- the shop
const products = [
  { id: 1, title: 'Canvas tote', price: 25 }, { id: 2, title: 'Leather backpack', price: 120 },
  { id: 3, title: 'Travel duffel', price: 85 }, { id: 4, title: 'Laptop sleeve', price: 40 },
  { id: 5, title: 'Weekender bag', price: 150 },
];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const failRate = Number(process.env.FAIL_RATE || '0.05');

// a child span around a (simulated) downstream call
async function call(name, attrs, minMs, maxMs) {
  return tracer.startActiveSpan(name, { attributes: attrs }, async (span) => {
    try {
      await sleep(minMs + Math.random() * (maxMs - minMs));
      if (Math.random() < failRate) {
        const err = new Error(`${name} failed`);
        span.recordException(err);
        span.setStatus({ code: otel.SpanStatusCode.ERROR, message: err.message });
        throw err;
      }
    } finally {
      span.end();
    }
  });
}

const app = express();
app.use(express.json());
app.use((req, res, next) => {
  const end = duration.startTimer();
  const t0 = Date.now();
  res.on('finish', () => {
    const route = req.route ? req.baseUrl + req.route.path : 'unmatched';
    end({ method: req.method, route, status: res.statusCode });
    if (!['/metrics', '/healthz'].includes(req.path)) {
      logger.log(res.statusCode >= 500 ? 'error' : 'info', 'request', {
        method: req.method, path: req.originalUrl, route, status: res.statusCode, duration_ms: Date.now() - t0,
      });
    }
  });
  next();
});

app.get('/healthz', (req, res) => res.send('ok'));
app.get('/metrics', async (req, res) => { res.set('Content-Type', register.contentType); res.send(await register.metrics()); });
app.get('/', (req, res) => res.json({ shop: 'best-bags', products: products.length }));
app.get('/products', (req, res) => res.json(products));
app.get('/products/:id', async (req, res) => {
  const product = products.find((p) => String(p.id) === req.params.id);
  if (!product) { logger.warn('product not found', { product_id: req.params.id }); return res.status(404).json({ error: 'not found' }); }
  try {
    await call('inventory.lookup', { 'product.id': product.id }, 5, 60);
  } catch (e) {
    logger.error('inventory lookup failed', { product_id: product.id, error: e.message });
    return res.status(500).json({ error: 'inventory unavailable' });
  }
  productViews.labels({ product_id: product.id, product_name: product.title, product_price: product.price }).inc();
  res.json({ ...product, traceId: otel.trace.getSpan(otel.context.active())?.spanContext().traceId });
});
app.post('/checkout', async (req, res) => {
  const product = products.find((p) => p.id === Number((req.body || {}).productId)) || products[0];
  try {
    await call('inventory.reserve', { 'product.id': product.id }, 10, 80);
    await call('payment.charge', { 'payment.amount': product.price, 'payment.currency': 'USD' }, 50, 400);
    orders.labels({ status: 'ok' }).inc();
    logger.info('order placed', { product_id: product.id, amount: product.price });
    res.json({ ok: true, product: product.title });
  } catch (e) {
    orders.labels({ status: 'failed' }).inc();
    logger.error('checkout failed', { product_id: product.id, error: e.message });
    res.status(502).json({ ok: false, error: e.message });
  }
});

const port = Number(process.env.PORT || 8080);
app.listen(port, () => logger.info('best-bags listening', { port }));
