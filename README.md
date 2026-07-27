```
  ___                   _____ ____  _____ 
 / _ \ _ __   ___ _ __ |_   _|  _ \| ____|
| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  
| |_| | |_) |  __/ | | | | | |  _ <| |___ 
 \___/| .__/ \___|_| |_| |_| |_| \_\_____|
      |_|

        -- launching soon --
```
### Aims:
1. Reduce cost, scale to zero where possible

2. Improve administrator & developer experience

3. Enable a stable production grade platform

4. Improve user experience

### Key tasks:

#### Completed:

1. Simplify and tidy the build system, make deployment output more readable **[DONE]**
2. Switch Terraform for OpenTofu - due to unclear licensing **[DONE]**
3. Remove Porter - due to Mongo/Cosmos requirement and general project decay **[DONE]**
4. Remove Cosmos - replace with Postgres **[DONE]**
5. Remove Service Bus - replace with Postgres database queue **[DONE]**

#### In progress / Upcoming:

7. Rewrite the airlock (fewer storage accounts, improve UX) **[UPCOMING]**
8. Route all Guacamole connections through single instance **[UPCOMING]**
9. Create software bill of materials and live version report **[UPCOMING]**
10. Replace Linux passwords with SSH keys **[UPCOMING]**
11. Remove secrets from Terraform state **[UPCOMING]**
12. Support a custom domain name on all user visible endpoints (Guacamole/Airlock) **[UPCOMING]** 

#### Cancelled:

6. Replace App Service/App Service plans with Azure Container Apps **[CANCELLED]**
