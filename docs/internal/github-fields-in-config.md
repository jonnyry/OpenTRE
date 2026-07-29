I think you've identified a broader UX issue than just "optional fields". The configuration is currently exposing an implementation detail ("GitHub integration") rather than asking the user what they're actually trying to do.
A newcomer doesn't think:

"I need to configure GitHub."
They think:
"I want to deploy OpenTRE."
The deployment method determines whether GitHub is involved.
Option 1: Group by deployment method (my favourite) # Deployment method:
```
# - local  : run make deploy from your machine # - github : deploy using GitHub Actions
deployment:
  method: local

github:
  owner:
  repo:
  environment:
```
Then make config can simply say:
Deployment method? [local/github]

If local, it skips all the GitHub setup.
If github, it asks for owner/repo/environment and configures OIDC and secrets.

This makes it obvious why those settings exist.

Option 2: Make GitHub an integration

```
integrations:
  github:
    enabled: false
    owner:
    repo:
    environment:
```
This tells users
"GitHub is an optional integration."
rather than
"GitHub is mandatory."
Option 3: Split the configuration
config.yaml

contains Azure/OpenTRE configuration.

github.yaml

contains
owner:
repo:
environment:

Only needed if you're using Actions.
I like this architecturally because GitHub isn't really part of the infrastructure—it's just one deployment mechanism.

Option 4: Make it explicit in comments
If you don't want to change the structure, comments alone can help a lot.
github:
```
  # Optional.
  #
  # Only required if you plan to deploy using GitHub Actions.
  # Leave these blank if you're deploying locally with `make`.
  owner:
  repo:
  environment:
```
This is the least disruptive.
Option 5: Generate the config interactively Rather than one static template:
Deployment method?

1) Local (make)
2) GitHub Actions

If they choose local, the generated config simply doesn't contain any GitHub section at all.
If they later decide to use CI, they can run

make config github

or
make configure-github

to append it.
I actually like this best because users only ever see settings that matter to them.

I'd also reconsider the naming
The section isn't really about GitHub. It's about GitHub Actions deployment.
Something like

```
cicd:
  provider: github
  owner:
  repo:
  environment:
```
or

```
deployment:
  method: github
  github:
    owner:
    repo:
    environment:
```

better reflects its purpose. Tomorrow you could support Azure DevOps or another CI system without the configuration feeling tied to GitHub.
My recommendation
I'd make the deployment method the primary choice and treat GitHub as conditional:

```
deployment:
  method: local   # local | github

github:
  owner:
  repo:
  environment:
```

Then make config behaves accordingly:
Local → ask only for Azure/OpenTRE settings.
GitHub → additionally create the OIDC service principal and upload repository secrets.
That keeps the common path simple while still making the CI/CD workflow discoverable, and it explains why the GitHub fields exist instead of leaving users wondering whether they're mandatory.

That's a good point. It suggests the GitHub settings aren't really describing a deployment method at all—they're describing an optional capability.
A user can:

Deploy entirely locally.
Deploy entirely via GitHub Actions.
Bootstrap via GitHub Actions, then continue locally.
Mostly work locally but occasionally use CI for upgrades.
Have multiple developers using different workflows against the same environment.
So making deployment.method mutually exclusive would actually misrepresent the system.
Instead, I'd separate what OpenTRE is from how you interact with it.

For example:

```
azure:
  ...

opentre:
  ...

automation:
  github:
    enabled: false
    owner:
    repo:
    environment:

or
automation:
  github:
    owner:
    repo:
    environment:

with a comment:
automation:
  github:
    # Optional.
    #
    # Used by `make config` to:
    #  - configure GitHub Actions OIDC authentication
    #  - upload repository secrets
    #
    # Not required if you only deploy using local `make` commands.
    owner:
    repo:
    environment:
```

I also wonder if the issue is less about the config file and more about make config itself.
At the moment it sounds like it asks for GitHub values because it might configure GitHub. Instead it could ask a higher-level question:

Configure GitHub Actions integration? [y/N]

If the answer is No, it simply skips those questions entirely.
If Yes, then it asks:

```
GitHub owner:
GitHub repository:
GitHub environment:
```

The resulting config could even omit the github section entirely until it's configured.
That way the configuration reflects reality:

Azure settings are always required.
OpenTRE settings are always required.
GitHub integration is optional and can be added later.
I think that's a more accurate mental model than trying to encode "deployment mode", because, as you've pointed out, users can legitimately mix local and CI workflows over the lifetime of the same deployment.
One other thought: the name github may be contributing to the confusion. The fields aren't needed because you're using GitHub—they're needed because make config is going to configure GitHub Actions authentication. A heading like github_actions, automation.github, or integrations.github makes it clearer that this is an optional integration rather than a core requirement.

Ah, that changes the design constraints quite a bit.
If the user is editing the YAML before running make config, then I'd lean towards not prompting at all. The config should be declarative.

For example:

```
github:
  enabled: false

  # Required only when enabled=true
  owner:
  repo:
  environment:
```

Then make config simply does:
enabled: false → skip GitHub entirely.
enabled: true → validate that owner, repo and environment are present, then configure OIDC and secrets.
That makes the configuration self-documenting and deterministic.
The only reason I'd keep the prompt is if you want to support users who forget to set enabled: true. In that case, a nice compromise is:

GitHub integration is disabled in config.yaml.
Skipping GitHub OIDC and repository secret configuration.

No prompt, just an informative message.
One thing I would consider changing is the naming. enabled doesn't quite capture the intent. This isn't enabling a feature inside OpenTRE—it's telling the setup tooling to perform GitHub configuration.
Something like:

```
github:
  configure: false

or
github:
  setup: false
```

reads more naturally:
If setup: true, make config will configure GitHub Actions authentication and repository secrets.
That feels a little less like a runtime feature flag and more like an instruction to the setup process.
Overall, I think if the configuration file is intended to be the thing users edit before running make config, then I'd trust it completely and remove the interactive prompt. That gives users one place to express their intent and avoids having the YAML and the prompt potentially disagree.

I think that is a very reasonable option, and it might actually be the best trade-off given the maturity of the project.
The danger with adding integrations: or a new boolean is that you are changing the conceptual model and potentially making the config more complicated to explain. If the current structure is already understood by existing users, a well-written comment may solve 90% of the problem.

Something like:

```
github:
  # Optional: only required if you want to configure GitHub Actions CI/CD.
  #
  # If deploying OpenTRE locally using make commands, leave these blank.
  #
  # When populated, `make config` will:
  # - create the GitHub OIDC service principal
  # - configure repository secrets
  #
  github_owner:
  github_repo:
  github_env:
```

Then the absence of values is the signal.
That has some advantages:

No new flag that is really an instruction to the tool.
No risk of setup_for_cicd: false becoming stale state.
The config stays focused on inputs.
Existing users don't have to migrate anything.
The one thing I'd probably change is the naming. If these are blank by default, names like:

```
github:
  github_owner:
  github_repo:
  github_env:
```
make it feel like they are mandatory. A small comment helps, but perhaps:

```
github:
  owner:
  repo:
  environment:
```

would be cleaner because the parent already says GitHub.
The mental model becomes:

```
github:
  # Optional integration. Leave empty for local-only deployments.
```

rather than:

```
github:
  # Why are these empty? Are they broken?
```

The other thing I like about this approach is that it keeps make config as an intent-aware tool. It can simply detect:
github.owner != empty

and decide:
"The user has supplied GitHub configuration; configure GitHub."
No extra state variable needed.
Given that you've already got the prompt, idempotency, and the ability to skip GitHub, I would probably resist adding a boolean unless you find users still confused after improving the comments. The simplest configuration that expresses the truth is often the best one.
