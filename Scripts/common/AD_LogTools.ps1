<#
.SYNOPSIS
    Fonctions communes de gestion des répertoires de journaux pour les scripts Active Directory.
.DESCRIPTION
    Ce fichier est destiné à être importé par dot-sourcing depuis les scripts du dépôt :
        . (Join-Path -Path $PSScriptRoot -ChildPath "..\common\AD_LogTools.ps1")

    Les journaux des scripts de gestion de mots de passe indiquent qui a réinitialisé quel
    compte et quand. Ils ne contiennent aucun secret, mais cette trace reste une information
    sensible : créés sans ACL explicite, les répertoires sous C:\logs héritent des
    permissions de la racine, souvent lisibles par le groupe Utilisateurs.
.NOTES
    Auteur: Julien Babin
    Version: 1.0
    Compatibilité: Windows PowerShell 5.1 et versions ultérieures
#>

Function New-ADRestrictedLogDirectory {
    <#
    .SYNOPSIS
        Garantit un répertoire de journaux accessible aux seuls SYSTEM et Administrateurs.
    .DESCRIPTION
        Le répertoire est créé s'il n'existe pas, et l'ACL restreinte est appliquée dans
        tous les cas, répertoire déjà présent compris : l'héritage est désactivé et seules
        deux entrées subsistent, SYSTEM et le groupe Administrateurs local, en contrôle
        total héritable par les fichiers du répertoire.

        Traiter aussi le répertoire existant est le cas le plus courant, et le seul qui
        compte sur un serveur où les versions précédentes de ces scripts ont déjà tourné :
        le répertoire y est déjà présent, avec les permissions heritées de C:\logs.

        L'opération est donc idempotente et volontairement normative : les ACE explicites
        déjà posées sur le répertoire sont purgées, sans quoi désactiver l'héritage
        laisserait subsister une éventuelle entrée explicite (un "Utilisateurs : Lecture"
        ajouté à la main, par exemple). Une exception ACL voulue sur ces répertoires doit
        donc être posée ailleurs que sur le répertoire lui-même.

        Les comptes sont désignés par leur SID bien connu et non par leur nom, qui est
        localisé ("BUILTIN\Administrators" n'existe pas sur un Windows en français).

        Un échec de pose d'ACL (droits insuffisants) est signalé mais n'interrompt pas le
        script appelant : la journalisation ne doit pas bloquer une opération AD en cours.
    .PARAMETER Path
        Chemin du répertoire de journaux.
    .EXAMPLE
        $logDir = New-ADRestrictedLogDirectory -Path "C:\logs\password_reset"
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = "Création idempotente d'un répertoire de journal, appelée pendant l'initialisation d'un script ; -WhatIf n'apporterait rien et empêcherait la journalisation.")]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $created = $false
    if (-not (Test-Path -Path $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
        $created = $true
    }

    try {
        $system = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::LocalSystemSid, $null)
        $admins = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::BuiltinAdministratorsSid, $null)

        $acl = Get-Acl -Path $Path
        # $true  : protéger des ACL héritées ; $false : ne pas recopier les règles héritées
        $acl.SetAccessRuleProtection($true, $false)

        # Purger les ACE explicites restantes : désactiver l'héritage ne les retire pas,
        # et sur un répertoire préexistant ce sont précisément elles qui pourraient
        # continuer à donner accès aux journaux.
        foreach ($identity in @($acl.Access | ForEach-Object { $_.IdentityReference } | Select-Object -Unique)) {
            $null = $acl.PurgeAccessRules($identity)
        }

        foreach ($identity in @($system, $admins)) {
            $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $identity,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
                 [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }

        Set-Acl -Path $Path -AclObject $acl
        if ($created) {
            Write-Verbose "Répertoire de journaux '$Path' créé, accès restreint à SYSTEM et Administrateurs."
        } else {
            Write-Verbose "Répertoire de journaux '$Path' déjà présent, ACL restreinte réappliquée (SYSTEM et Administrateurs)."
        }
    } catch {
        Write-Host "Avertissement: Impossible de restreindre les permissions du répertoire de journaux '$Path': $_" -ForegroundColor Yellow
        Write-Host "Ses permissions restent inchangées (héritées de son parent, ou telles que trouvées). Vérifiez ses ACL manuellement: icacls '$Path'" -ForegroundColor Yellow
    }

    return $Path
}
