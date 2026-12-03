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
        Crée si besoin un répertoire de journaux accessible aux seuls SYSTEM et Administrateurs.
    .DESCRIPTION
        À la création, l'héritage est désactivé et seules deux entrées sont posées :
        SYSTEM et le groupe Administrateurs local, en contrôle total, héritable par les
        fichiers du répertoire.

        Les comptes sont désignés par leur SID bien connu et non par leur nom, qui est
        localisé ("BUILTIN\Administrators" n'existe pas sur un Windows en français).

        Si le répertoire existe déjà, ses ACL ne sont pas modifiées : le script ne présume
        pas d'une configuration mise en place volontairement par l'administrateur.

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

    if (Test-Path -Path $Path) {
        Write-Verbose "Le répertoire de journaux '$Path' existe déjà, ses ACL ne sont pas modifiées."
        return $Path
    }

    New-Item -ItemType Directory -Path $Path -Force | Out-Null

    try {
        $system = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::LocalSystemSid, $null)
        $admins = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::BuiltinAdministratorsSid, $null)

        $acl = Get-Acl -Path $Path
        # $true  : protéger des ACL héritées ; $false : ne pas recopier les règles héritées
        $acl.SetAccessRuleProtection($true, $false)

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
        Write-Verbose "Répertoire de journaux '$Path' créé, accès restreint à SYSTEM et Administrateurs."
    } catch {
        Write-Host "Avertissement: Impossible de restreindre les permissions du répertoire de journaux '$Path': $_" -ForegroundColor Yellow
        Write-Host "Le répertoire hérite des permissions de son parent. Vérifiez ses ACL manuellement." -ForegroundColor Yellow
    }

    return $Path
}
