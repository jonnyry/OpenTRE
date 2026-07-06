# Azure TRE templates

## workspaces:

templates/workspaces/airlock-import-review                             tre-workspace-airlock-import-review           mytreacr.azurecr.io/tre-workspace-airlock-import-review:v0.15.0
templates/workspaces/base                                              tre-workspace-base                            mytreacr.azurecr.io/tre-workspace-base:v2.8.3
templates/workspaces/unrestricted                                      tre-workspace-unrestricted                    mytreacr.azurecr.io/tre-workspace-unrestricted:v0.13.7

## shared_services:

templates/shared_services/admin-vm                                     tre-shared-service-admin-vm                   mytreacr.azurecr.io/tre-shared-service-admin-vm:v0.5.4
templates/shared_services/airlock_notifier                             tre-shared-service-airlock-notifier           mytreacr.azurecr.io/tre-shared-service-airlock-notifier:v1.0.10
templates/shared_services/certs                                        tre-shared-service-certs                      mytreacr.azurecr.io/tre-shared-service-certs:v0.7.10
templates/shared_services/cyclecloud                                   tre-shared-service-cyclecloud                 mytreacr.azurecr.io/tre-shared-service-cyclecloud:v0.7.5
templates/shared_services/databricks-auth                              tre-shared-service-databricks-private-auth    mytreacr.azurecr.io/tre-shared-service-databricks-private-auth:v0.1.14
templates/shared_services/firewall                                     tre-shared-service-firewall                   mytreacr.azurecr.io/tre-shared-service-firewall:v1.6.1
templates/shared_services/gitea                                        tre-shared-service-gitea                      mytreacr.azurecr.io/tre-shared-service-gitea:v1.2.2
templates/shared_services/sonatype-nexus-vm                            tre-shared-service-sonatype-nexus             mytreacr.azurecr.io/tre-shared-service-sonatype-nexus:v3.7.8

## workspace_services:

templates/workspace_services/azureml                                   tre-service-azureml                           mytreacr.azurecr.io/tre-service-azureml:v1.1.4
templates/workspace_services/azuresql                                  tre-workspace-service-azuresql                mytreacr.azurecr.io/tre-workspace-service-azuresql:v1.0.17
templates/workspace_services/databricks                                tre-service-databricks                        mytreacr.azurecr.io/tre-service-databricks:v1.0.16
templates/workspace_services/gitea                                     tre-workspace-service-gitea                   mytreacr.azurecr.io/tre-workspace-service-gitea:v1.3.3
templates/workspace_services/guacamole                                 tre-service-guacamole                         mytreacr.azurecr.io/tre-service-guacamole:v0.14.2
templates/workspace_services/health-services                           tre-workspace-service-health                  mytreacr.azurecr.io/tre-workspace-service-health:v0.3.5
templates/workspace_services/mysql                                     tre-workspace-service-mysql                   mytreacr.azurecr.io/tre-workspace-service-mysql:v1.0.12
templates/workspace_services/ohdsi                                     tre-workspace-service-ohdsi                   mytreacr.azurecr.io/tre-workspace-service-ohdsi:v0.3.7
templates/workspace_services/openai                                    tre-workspace-service-openai                  mytreacr.azurecr.io/tre-workspace-service-openai:v1.0.8

## user_resources:

guacamole/user_resources/guacamole-azure-export-reviewvm               tre-service-guacamole-export-reviewvm         mytreacr.azurecr.io/tre-service-guacamole-export-reviewvm:v0.3.6
guacamole/user_resources/guacamole-azure-import-reviewvm               tre-service-guacamole-import-reviewvm         mytreacr.azurecr.io/tre-service-guacamole-import-reviewvm:v0.4.5
guacamole/user_resources/guacamole-azure-linuxvm                       tre-service-guacamole-linuxvm                 mytreacr.azurecr.io/tre-service-guacamole-linuxvm:v1.4.3
guacamole/user_resources/guacamole-azure-windowsvm                     tre-service-guacamole-windowsvm               mytreacr.azurecr.io/tre-service-guacamole-windowsvm:v1.4.5





# Open TRE templates

opentre/services/airlock-processor
opentre/services/api
opentre/services/resource-processor
opentre/templates/base-template
opentre/templates/opentre-workspace-base
opentre/templates/opentre-workspace-unrestricted
opentre/templates/opentre-service-guacamole-linuxvm
opentre/templates/opentre-service-guacamole
