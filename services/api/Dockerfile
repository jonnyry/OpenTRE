FROM python:3.12-slim-bookworm AS base

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ------------------------------------------------------------------------------
# Install python packages
# ------------------------------------------------------------------------------

COPY requirements.txt /.
RUN pip3 install --no-cache-dir -r requirements.txt


# ------------------------------------------------------------------------------
# Run tests
# ------------------------------------------------------------------------------

FROM base AS test

COPY requirements-dev.txt /.
RUN pip3 install --no-cache-dir -r requirements-dev.txt

COPY . /api
WORKDIR /api

RUN ./run_tests_and_exit_successfully.sh


# ------------------------------------------------------------------------------
# Copy test results to a separate image
# ------------------------------------------------------------------------------

FROM scratch AS test-results

COPY --from=test /test-results/* /.


# ------------------------------------------------------------------------------
# Create a runtime image
# ------------------------------------------------------------------------------

FROM base AS runtime

COPY . /api
WORKDIR /api

RUN groupadd -r api && useradd -r -s /bin/false -g api api_user

# hadolint ignore=DL3066
USER api_user

CMD ["gunicorn", "main:app", "--bind", "0.0.0.0:8000", "-k", "uvicorn.workers.UvicornWorker","--timeout", "60", "--workers", "5"]
