# Stripe integration benchmark

Compare the same Stripe v0.4.0 contract and the same two Guzzle responses across three SDKs. Variant A uses generator/runtime 2.0.0. B uses generator 3.0.0 and runtime 2.1.0. C uses the integrated candidate. Defaults point to the public source commits with identical executable content to the local integration merges. See the [original results and exact revisions](../results/2026-12-10-stripe-integration/REPORT.md).

Run from Bash with Git, Docker and Python 3 available. Pass existing checkouts that contain the refs listed above.

~~~bash
STRIPE_CPU=6 bash benchmark/inputs/stripe-integration/reproduce.sh \
  /path/to/sdk-generator /path/to/sdk-runtime /path/to/typed-array \
  /path/to/stripe-sdk /tmp/sdk-stripe-integration
~~~

Choose an available CPU or omit STRIPE_CPU. Use STRIPE_PYTHON=python in Git Bash if needed. Set STRIPE_IMAGE=sdk-stripe-release-replay:8.4.28 to reuse an existing image. SDK_GENERATOR_REF, SDK_RUNTIME_REF and TYPED_ARRAY_REF select the C commits. To repeat with an alternative dependency resolution, set STRIPE_REFRESH_DEPS=1 and retain the generated lockfiles. The candidate aliases exist only in the disposable Composer installs.

The preflight compares the method, URI, headers, body and hydrated fields for one customer and for a list of 50. Two series of 60 paired blocks per scenario alternate the three SDKs and two OPcache modes. Each retained fresh process runs one first call, one second call and 100 later calls. The summaries report median, interquartile range and paired-bootstrap intervals. Sizes measure generated PHP only. Timing takes place after generation and installation, without network, in a container with a read-only SDK volume.
