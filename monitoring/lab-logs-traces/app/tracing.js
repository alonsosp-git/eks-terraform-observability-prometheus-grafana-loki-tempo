// OpenTelemetry tracing - loaded before the app (node -r ./tracing.js app.js) so http and express are instrumented.
// Where the spans go and the service name come from the standard OTEL_* environment variables set in the
// Deployment: OTEL_SERVICE_NAME, OTEL_EXPORTER_OTLP_ENDPOINT (the OpenTelemetry Collector), OTEL_RESOURCE_ATTRIBUTES.
const { NodeSDK } = require('@opentelemetry/sdk-node');
const { HttpInstrumentation } = require('@opentelemetry/instrumentation-http');
const { ExpressInstrumentation } = require('@opentelemetry/instrumentation-express');

const sdk = new NodeSDK({
  instrumentations: [
    new HttpInstrumentation({ ignoreIncomingRequestHook: (req) => ['/metrics', '/healthz'].includes(req.url) }),
    new ExpressInstrumentation(),
  ],
});
sdk.start();
process.on('SIGTERM', () => { sdk.shutdown().finally(() => process.exit(0)); });
