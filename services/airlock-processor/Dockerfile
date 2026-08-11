FROM mcr.microsoft.com/azure-functions/python:4-python3.12 AS base

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ------------------------------------------------------------------------------
# Install python packages
# ------------------------------------------------------------------------------

COPY requirements.txt /
RUN pip install --no-cache-dir -r /requirements.txt


# ------------------------------------------------------------------------------
# Run tests
# ------------------------------------------------------------------------------

FROM base AS test

COPY requirements-dev.txt /
RUN pip install --no-cache-dir -r /requirements-dev.txt

WORKDIR /app

COPY . .
RUN /app/run_tests_and_exit_successfully.sh


# ------------------------------------------------------------------------------
# Copy test results to a separate image
# ------------------------------------------------------------------------------

FROM scratch AS test-results

COPY --from=test /test-results/* /


# ------------------------------------------------------------------------------
# Create a runtime image
# ------------------------------------------------------------------------------

FROM base AS runtime

ENV AzureWebJobsScriptRoot=/home/site/wwwroot
ENV AzureFunctionsJobHost__Logging__Console__IsEnabled=true

COPY . /home/site/wwwroot
