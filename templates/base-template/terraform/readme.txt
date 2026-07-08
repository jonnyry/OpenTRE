providers_base.tf
=================

This file declares the OpenTofu provider requirements for the base image. It is
used during the base image build to download all required providers into the image
layer, so that derived images can use them without needing network access to the
OpenTofu registry.

The providers are downloaded once into the base image at:

    /template/terraform/.terraform/providers

Derived images inherit this layer and use the providers directly via the
filesystem mirror configured in .tofurc.


WARNING - DO NOT MOVE THIS FILE
================================

The path to this file is hardcoded in the repository linter script:

    common/scripts/tofu-validate.sh

The linter copies providers_base.tf into each derived template's terraform/
directory before running `tofu validate`, so that validation can resolve
providers without a network connection or a full image build.

If this file is moved, the linter will fail with:

    Error: providers_base.tf not found at <path>

If you need to move this file, update the TOFU_BASE_PROVIDERS variable in
tofu-validate.sh to reflect the new path.
