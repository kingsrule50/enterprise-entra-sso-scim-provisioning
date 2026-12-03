$Root         = Join-Path $HOME 'enterprise-entra-sso-scim-provisioning'
$StatePath    = Join-Path $Root 'private\lab-state.json'
$EvidencePath = Join-Path $Root 'private\evidence\SSO-Evidence.csv'
$Domain       = 'm365.kingsruleusa.com'
$GraphBase    = 'https://graph.microsoft.com/v1.0'
 
function Get-LabState { Get-Content $StatePath -Raw | ConvertFrom-Json -AsHashtable }
function Save-LabState($State) { $State | ConvertTo-Json -Depth 6 | Set-Content $StatePath }
 
function Assert-LabTenant {
    $ctx = Get-MgContext
    if (-not $ctx -or $ctx.TenantId -ne (Get-LabState).TenantId) { throw 'Wrong tenant or not connected. STOP.' }
}
 
function Connect-Lab {
    $s = Get-LabState
    Connect-MgGraph -TenantId $s.TenantId -ContextScope Process -NoWelcome -Scopes @(
        'User.ReadWrite.All','Group.ReadWrite.All','Application.ReadWrite.All',
        'AppRoleAssignment.ReadWrite.All','User.RevokeSessions.All','AuditLog.Read.All','Directory.Read.All')
    Assert-LabTenant
    "Connected as $((Get-MgContext).Account) to the approved tenant"
}
 
function Save-SSOSnapshot {
    param(
        [Parameter(Mandatory)][ValidateSet('rpatel','jkim','tnguyen')][string]$Persona,
        [Parameter(Mandatory)][ValidatePattern('^RITM\d{7}$')][string]$RequestId,
        [Parameter(Mandatory)][ValidateSet('Baseline','Joiner','Mover-Before','Mover-After','Leaver')][string]$Stage)
    $s  = Get-LabState
    $u  = Get-MgUser -UserId $s.Users[$Persona] -Property Id,UserPrincipalName,AccountEnabled
    $in = $u.Id -in @(Get-MgGroupMember -GroupId $s.Group.Id -All | Select-Object -ExpandProperty Id)
    $direct = @(Get-MgUserAppRoleAssignment -UserId $u.Id -All | Where-Object ResourceId -eq $s.App.SpId).Count
    $row = [pscustomobject]@{
        TimestampUTC = (Get-Date).ToUniversalTime().ToString('o'); RequestID = $RequestId; Stage = $Stage
        Identity = $u.UserPrincipalName; AccountEnabled = $u.AccountEnabled; InSsoGroup = $in
        DirectAssignments = $direct; AppAccess = ($u.AccountEnabled -and ($in -or $direct -gt 0)) }
    $row | Export-Csv $EvidencePath -Append
    $row
}
 
function Get-SSOSignIns([int]$Top = 25) {
    $s = Get-LabState
    (Invoke-MgGraphRequest -Method GET -Uri "$GraphBase/auditLogs/signIns?`$filter=appId eq '$($s.App.AppId)' and createdDateTime ge $((Get-Date).ToUniversalTime().AddDays(-2).ToString('yyyy-MM-ddTHH:mm:ssZ'))&`$top=$Top").value |
        ForEach-Object { [pscustomobject]@{ Time = $_.createdDateTime; User = $_.userPrincipalName
            ErrorCode = $_.status.errorCode; Reason = $_.status.failureReason } }
}
