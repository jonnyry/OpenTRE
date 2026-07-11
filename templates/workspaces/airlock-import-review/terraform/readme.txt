The terraform files in this folder are merged with the base workspace
terraform files at build time.

The files have an _irr.terraform suffix to them:

1. _irr is used to ensure the files don't overwrite files of the same name
 in the base workspace, which is merged with this folder at build time.

2. .terraform file extension is used to prevent tofu validate from running on
 these files.  Since the terraform files in this folder only make sense
 when colocated with the base workspace terraform, they can't be validated
 independently.
