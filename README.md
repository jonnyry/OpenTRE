```
  ___                   _____ ____  _____ 
 / _ \ _ __   ___ _ __ |_   _|  _ \| ____|
| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  
| |_| | |_) |  __/ | | | | | |  _ <| |___ 
 \___/| .__/ \___|_| |_| |_| |_| \_\_____|
      |_|

        -- private preview --
```

An Open Source Trusted Research Environment, built for Azure.

### Aims

1. Reduce cost, scale to zero where possible

2. Improve administrator & developer experience

3. Improve user experience

### Documentation

Please see Open TRE documentation at [https://jonnyry.github.io/OpenTRE/](https://jonnyry.github.io/OpenTRE/)

### Project evolution

Open TRE is an independent, experimental fork of Microsoft's [Azure TRE](https://github.com/microsoft/azuretre). Please see the [Change log](https://jonnyry.github.io/OpenTRE/change-log/) for a summary of what's new. 

### Project status

The project is shared to make its architectural changes, improvements and learnings available to the wider TRE community.

**Development is currently paused as of December 2026, and the project is provided as-is, without any guarantees of ongoing maintenance, support, security updates or compatibility with future Azure TRE releases.**

Open TRE has not been security audited or certified for production use. Organisations should independently assess the code, architecture, security controls and operational requirements before deploying it.

### Key tasks

#### Completed:

1. Simplify and tidy the build system, make deployment output more readable **[DONE]**
2. Switch Terraform for OpenTofu - due to unclear licensing **[DONE]**
3. Remove Porter - due to Mongo/Cosmos requirement and general project decay **[DONE]**
4. Remove Cosmos - replace with Postgres **[DONE]**
5. Remove Service Bus - replace with Postgres database queue **[DONE]**

#### In progress / Upcoming:

6. Rewrite the airlock (fewer storage accounts, improve UX) **[UPCOMING]**
7. Route all Guacamole connections through single instance **[UPCOMING]**
8. Create software bill of materials and live version report **[UPCOMING]**
9. Replace Linux passwords with SSH keys **[UPCOMING]**
10. Remove secrets from Terraform state **[UPCOMING]**
11. Support a custom domain name on all user visible endpoints (Guacamole/Airlock) **[UPCOMING]** 
