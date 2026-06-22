data "local_file" "airlock_processor_version" {
  filename = "${path.root}/../../services/airlock-processor/_version.py"
}