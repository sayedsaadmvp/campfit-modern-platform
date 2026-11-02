# Switch Github Account

## Authenticate Both Accounts
```
Remove-Item Env:GITHUB_TOKEN -ErrorAction SilentlyContinue
Remove-Item Env:GH_TOKEN -ErrorAction SilentlyContinue

gh auth login --hostname github.com --git-protocol https --web
# Repeat while signed into the second GitHub account
gh auth login --hostname github.com --git-protocol https --web

gh auth status
```

## sayedsaadmvp
```
.\scripts\Switch-GitHubAccount.ps1 -User sayedsaadmvp
```

## sayedsaad07
```
.\scripts\Switch-GitHubAccount.ps1 -User sayedsaad07
```