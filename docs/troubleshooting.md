# Troubleshooting - SSO and SCIM Provisioning (Lab 2)

Every problem below happened during the build. Each one is listed with its cause and the fix I used.

| Symptom | Cause | Fix |
|---------|-------|-----|
| Certificate (Raw) download greyed out | Entra enables the download only after Basic SAML Configuration is saved | Save the Toolkit's standard values first, then download |
| Certificate thumbprint changed after the first save | The certificate shown before saving was a placeholder | Download after the first save and compare the file's thumbprint with the portal |
| Toolkit needs Entra values before showing its own URLs | The Toolkit's Create form asks for the Login URL, Identifier and certificate | Configure Entra with standard values, create the Toolkit configuration, then switch Entra's Reply URL and Sign-on URL to the configuration-specific ones |
| "Permission being assigned was not found on application" | Assigning "Default Access" (empty GUID) to an app that defines its own role | Read `AppRoles` and assign the app's enabled role (`msiam_access`) |
| Request type dropdown empty in the ServiceNow catalog | Select Box variable had no Question Choices | Add Joiner, Mover and Leaver as choices |
| Work note not visible on the ticket | Note added to the REQ instead of the RITM | Open REQ → Requested Items → RITM |
| "Your account or password is incorrect" for the leaver | Wrong password: Entra checks the password before reporting a disabled account | Use the correct password; the disabled account then returns 50057 |
| Sign-in log query timed out after 300 seconds | Query had no date range | Add `createdDateTime ge <date>` to the filter |
| SCIM sample blocked on Windows: "An Application Control policy has blocked this file" | Smart App Control blocks unsigned, locally built DLLs | Run the endpoint in WSL Ubuntu rather than turning off Smart App Control (it can't be turned back on without reinstalling Windows) |
| `dotnet-sdk-8.0` not found on Ubuntu 26.04 | .NET 8 reached end of support in November 2026 | Install `dotnet-sdk-10.0` and retarget to net10.0 |
| Windows can't trust the HTTPS dev certificate from WSL | The certificate was created inside the Linux environment | Use HTTP bound to localhost only; never skip certificate validation |
| Joiner screenshot column wrapped ("acti / ve") | Column sized to the value, not the header | Rename the column header or use `Out-String -Width 200` |
