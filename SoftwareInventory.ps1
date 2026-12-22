# COMMON coding
CLS
$StatusOBJ = [PSCustomObject] [ordered] @{Scripterror = $false;
                                          ScriptChange = $false;
                                          ScriptAction = $false;
                                          }
$InformationPreference = "Continue"
$WarningPreference = "Continue"
$ErrorActionPreference = "Stop"
$myhost = $ADHC_Computer.ToUpper()
$ScriptVersion = " -- Version: 1.0.7"

function Report ([string]$level, [string]$line, [object]$Obj, [string]$file ) {
    switch ($level) {
        ("N") {$rptline = $line}
        ("H") {
            $rptline = "-------->".Padright(10," ") + $line
        }
        ("I") {
            $rptline = "Info    *".Padright(10," ") + $line
        }
        ("A") {
            $rptline = "Caution *".Padright(10," ") + $line
        }
        ("B") {
            $rptline = "        *".Padright(10," ") + $line
        }
        ("C") {
            $rptline = "Change  *".Padright(10," ") + $line
            $obj.scriptchange = $true
        }
        ("W") {
            $rptline = "Warning *".Padright(10," ") + $line
            $obj.scriptaction = $true
        }
        ("E") {
            $rptline = "Error   *".Padright(10," ") + $line
            $obj.scripterror = $true
        }
        ("G") {
            $rptline = "GIT:    *".Padright(10," ") + $line
        }
        default {
            $rptline = "Error   *".Padright(10," ") + "Messagelevel $level is not valid"
            $Obj.Scripterror = $true
        }
    }
    Add-Content $file $rptline

}

function Running-Elevated
{
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object System.Security.Principal.WindowsPrincipal($id)

    if ($p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)) { 
        $adm = $true 
    }      
    else { 
        $adm = $false 
    }
    $MyAuth = [PSCustomObject] [ordered] @{ID = $id;
                                           Principal = $p; 
                                           Administrator = $adm}
    return $MyAuth 
 } 

 try {
    $Node = " -- Node: " + $env:COMPUTERNAME
    $d = Get-Date
    $Datum = " -- Date: " + $d.ToString("dd-MM-yyyy")
    $Tijd = " -- Time: " + $d.ToString("HH:mm:ss")

    $myname = $MyInvocation.MyCommand.Name
    $FullScriptName = $MyInvocation.MyCommand.Definition
    $mypath = $FullScriptName.Replace($MyName, "")

    $Scriptmsg = "*** STARTED *** " + $mypath + " -- PowerShell script " + $MyName + $ScriptVersion + $Datum + $Tijd +$Node
    Write-Information $Scriptmsg 

    $LocalInitVar = $mypath + "InitVar.PS1"
    $InitObj = & "$LocalInitVar" "OBJECT"

    if ($Initobj.AbEnd) {
        # Write-Warning "YES"
        throw "INIT script $LocalInitVar Failed"

    }

       
# END OF COMMON CODING  


# Init reporting file
    
    $dir = $ADHC_TempDirectory + $ADHC_SoftwareInventory.Directory
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $Tempfile = $dir + $ADHC_SoftwareInventory.Name
    Set-Content $Tempfile $Scriptmsg -force

    foreach ($entry in $InitObj.MessageList){
        Report $entry.Level $entry.Message $StatusObj $Tempfile
    } 

    $el = Running-Elevated

    $u = $el.id.Name
    $ia = $el.Principal.Identity.IsAuthenticated
    
    if (-not($el.Administrator)) {
        $record =  "*** Script NOT running as administrator (Current user is $u (IsAuthenticated = $ia))"
        Report "E" $record $StatusObj $Tempfile         
    }
    else {
        $record =  "*** Script running as administrator (Current user is $u (IsAuthenticated = $ia))"
        Report "I" $record $StatusObj $Tempfile 
    } 
}
catch {
    $ErrorMessage = $_.Exception.Message
    $FailedItem = $_.Exception.ItemName
    $record = "Errormessage = " + $ErrorMessage + "Failed item =  " + $FailedItem
    $Dump = $_.Exception.ToString()
    Report "E" $record $StatusObj $Tempfile  
}

try {
    if (!$StatusObj.scripterror) {

        $templist = @()
        # My code here
        # ====================================
        # Collect Software Inventory - Modern PowerShell Approach
        # Replaces WMIC for completeness and future-proofing

        # 1. Scan Windows Installer (MSI) via Get-Package (Modern)
        # Dit pakt software die via de Windows Installer service is geregistreerd
        try {
            $Packages = Get-Package -ErrorAction SilentlyContinue | Where-Object { $_.ProviderName -ne "msu"}
            # 'Programs|Chocolatey|Npm|Pip' -or 
            #    $_.Name -ne $null}
            $dt = Get-Date
            foreach ($pkg in $Packages) {
                $templist += [PSCustomObject]@{
                    Order       = 2
                    Source      = 'Get-Package - ' + $pkg.ProviderName
                    Name        = $pkg.Name
                    Version     = $pkg.Version
                    Vendor      = "Unknown"
                    InstallDate = "20000101"
                    InstallLocation = $pkg.Source
                    Computer    = $env:COMPUTERNAME
                    TimeStamp   = $dt            
                }
            }
    
        } 
        catch {
            $msg = "Fout bij Get-Package ("+  $pkg.Name + ") :" + $_.ErrorDetails.Message
            Report "E" $msg $StatusObj $Tempfile
        }
        finally {
            $msg = "Reading Get-Package ended"
            Report "I" $msg $StatusObj $Tempfile
        }

        # 2. Scan Register Uninstall Keys (Voor niet-MSI software)
        # Dit vult de gaten op die WMIC laat vallen
        $RegistryPaths = @(
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
        )
        $dt = Get-Date
        $pathno = 0
        foreach ($Path in $RegistryPaths) {
            try {
                $pathno += 1
                $Keys = Get-ChildItem -Path $Path -ErrorAction SilentlyContinue
            
                foreach ($Key in $Keys) {
                    $Props = Get-ItemProperty -Path $Key.PSPath -ErrorAction SilentlyContinue
            
                    # Filter op naam, want sommige keys zijn leeg of testkeys
                    if ($Props.DisplayName) {
                        if ([string]::IsNullOrEmpty($Props.Publisher)) {
                            $lev = "Unknown"
                        }
                        else {
                            $lev = $Props.Publisher
                            if ($lev -eq "Uw bedrijfsnaam") {
                                    $lev = "Unknown"
                            }
                        }
                        $templist += [PSCustomObject]@{
                            Order       = 1
                            Source      = 'Registry ' + $pathno
                            Name        = $Props.DisplayName
                            Version     = $Props.DisplayVersion
                            Vendor      = $lev
                            InstallDate = $Props.InstallDate # Vaak YYYYMMDD formaat
                            InstallLocation = $Props.InstallLocation
                            Computer    = $env:COMPUTERNAME
                            TimeStamp   = $dt                      
                            }
                    }
                }
            } 
            catch {
                $msg = "Fout bij Registry $pathno (" +  $Props.DisplayName + ") :" + $_.ErrorDetails.Message
                Report "E" $msg $StatusObj $Tempfile
            }
            finally {
            $msg = "Reading Registry ($Path) ended"
            Report "I" $msg $StatusObj $Tempfile
            }
        }

        # 3. Scan Appx (Store Apps) voor volledigheid
        try {
            $dt = Get-Date
            $Apps = Get-AppxPackage -AllUsers | Where-Object { $_.IsFramework -eq $false }
            foreach ($app in $Apps) {
                $lev = $app | Get-AppxPackageManifest | % {$_.Package.Properties.PublisherDisplayName}
                if (($lev -eq "ms-resource:PublisherDisplayName") -or ([string]::IsNullOrEmpty($lev))) {
                    $lev = "Unknown"
                }
                if ($app.Name) {
                    $name = $app.Name.Replace("Microsoft.", "")
                    $name = $name.Replace("Windows.", "")
                }
                if ($name -match "MicrosoftCorporationII.WinAppRuntime.*") {
                    $name = $name.Replace("MicrosoftCorporationII.","")
                    $name = $name.Replace(".","~")
                }
                # exclude some names here
                if (($name -match "MicrosoftEdge.*") -or ($name -match "Winget.*")) {
                    $name = $name.Replace(".","~")
                }
        
                # take last part after the dot as name
                $spl = $name.Split(".")
                $h = $spl.Count - 1
                $name = $spl[$h]

                # Include excluded names
                $name = $name.Replace("~",".")

                # if ($name -eq "Source") { exit}
        
                $templist += [PSCustomObject]@{
                    Order       = 3
                    Source      = 'Appx (Store)'
                    Name        = $name
                    Version     = $app.Version
                    Vendor      = $lev
                    InstallDate = "20000101" # Appx geeft installatie datum vaak niet direct in deze vorm
                    InstallLocation = $app.InstallLocation
                    Computer    = $env:COMPUTERNAME
                    TimeStamp   = $dt       
                }
            }
        } 
        catch {
            $msg = "Fout bij Get-AppxPackage (" +  $name + ") :" + $_.ErrorDetails.Message
            Report "E" $msg $StatusObj $Tempfile
        }
        finally {
            $msg = "Reading Get-AppxPackage ended"
            Report "I" $msg $StatusObj $Tempfile
        }
   
        $swlist = $templist | Sort-Object -Property Name,Version,Order
        $SoftwareList = @()
        $now = Get-Date
        $yyyymmdd = $now.ToString("yyyyMMdd").TrimEnd()      

        # DUMP de volledige lijst naar CSV voor debugging purposes
        $csvfile = $ADHC_WmicDirectory + "WMIC_" + $myhost.Replace("-","_") + "_" + $yyyymmdd + ".csv"
        $swlist | Export-Csv -Path $csvfile -NoTypeInformation -Encoding UTF8 -Delimiter ';'

        # Get the best data for every package in the list
        $first = $true
        $uname = "~#~"
        $uversion = "~#~"
        $origin = ''
  
        foreach ($entry in $swlist) {
            # Check for valid version 
            if (![string]::IsNullOrEmpty($entry.Version)) {
                if ($entry.Version.Contains(".")) {
                    $versionvalid = $true
                }
                else {
                    $versionvalid = $false
                }     
            }
        
            if (($entry.Name -ne $Uname) -or ($first)) {
            # new entry, output current entry except when this is the first entry
                if (!$first) {                
                
                    # If this is not the first entry, output the just competed object with best values 
                    # Eliminate version indication from name, if present
                    if ($uversion) {
                        $uname = $uname.Replace($uversion, "") 
                    }
                    $unique = [PSCustomObject] @{
                            Name        = $Uname;
                            Version     = $Uversion;
                            Vendor      = $Uvendor;
                            InstallDate = $UInstallDate;
                            InstallLocation = $UInstallLocation;
                            Computer    = $UComputer;
                            TimeStamp   = $UTimestamp; 
                            Origin      = $Origin                      
                            }
                    $SoftwareList += $unique  
                    $origin = '' 
                    $uvendor = "*** Unknown ***"                  
                }
                        
                $first = $false

                # reinit best values to new entry
                $Usource = $entry.Source
                $Uname = $entry.Name
                $Uversion = $entry.Version
                if ($entry.Vendor -ne "Unknown") {
                    $Uvendor = $entry.Vendor
                }
                $UInstallDate = $entry.InstallDate
                $UInstallLocation = $entry.InstallLocation
                $UComputer = $entry.Computer
                $UTimestamp =$entry.Timestamp   
                $origin = $entry.Source
              
            }
            else {
                $origin = $origin + " + " + $entry.Source  
                if ($versionvalid) {
                    $uversion = $entry.version                
                }  
                if ($entry.Vendor -ne "Unknown") {
                    $Uvendor = $entry.Vendor
                }
            }
        }
        # output last entry
        $unique = [PSCustomObject] @{
                            Name        = $Uname;
                            Version     = $Uversion;
                            Vendor      = $Uvendor;
                            InstallDate = $UInstallDate;
                            InstallLocation = $UInstallLocation;
                            Computer    = $UComputer;
                            TimeStamp   = $UTimestamp;
                            Origin      = $Origin                         
                            }
        $SoftwareList += $unique

       

        $msg = "Inventory voltooid."
        Report "I" $msg $StatusObj $Tempfile
    }
# =============================
    if (!$StatusObj.scripterror) {
        try {
            $msg = "Proces the software list and write it to dataset"
            Report "I" $msg $StatusObj $Tempfile

            $nrofinstallationsWMIC = 0

            # get maximum length of each field, for report alignment
            $comphead = "Computer"
            $timehead = "Timestamp"
            $idathead = "InstallDate"
            $ilochead = "InstallLocation"
            $namehead = "Name"
            $vendhead = "Vendor"
            $vershead = "Version"
            $orighead = "Origin"
            $complen = $comphead.Length
            $timelen = $timehead.Length
            $idatlen = $idathead.Length
            $iloclen = $ilochead.Length
            $namelen = $namehead.Length
            $vendlen = $vendhead.Length
            $verslen = $vershead.Length
            $origlen = $orighead.Length

            foreach ($entry in $softwarelist) {
                if ($entry.Name.Length -gt $namelen) {
                    $namelen = $entry.Name.Length
                }
                if ($entry.Version.Length -gt $verslen) {
                    $verslen = $entry.Version.Length
                }
                if ($entry.Vendor.Length -gt $vendlen) {
                    $vendlen = $entry.Vendor.Length
                }
                if ($entry.InstallDate.Length -gt $idatlen) {
                    $idatlen = $entry.InstallDate.Length
                }
                if ($entry.InstallLocation.Length -gt $iloclen) {
                    $iloclen = $entry.InstallLocation.Length
                }
                if ($entry.Computer.Length -gt $complen) {
                    $complen = $entry.Computer.Length
                }
                if ($entry.Timestamp.ToString("yyyy-MM-dd HH:mm:ss").Length -gt $timelen) {
                    $timelen = $entry.Timestamp.ToString("yyyy-MM-dd HH:mm:ss").Length
                }
                 if ($entry.Origin.Length -gt $origlen) {
                    $origlen = $entry.Origin.Length
                }

            }           
          
            
            $SWfile = $ADHC_WmicTempDir + "TEMP_" + $myhost.TrimEnd() + ".txt"

            $record = $comphead.Padright($complen+2, " ") +
                        $timehead.Padright($timelen+2, " ") +
                        $idathead.Padright($idatlen+2, " ") +
                        $ilochead.Padright($iloclen+2, " ") +
                        $namehead.Padright($namelen+2, " ") +
                        $vendhead.Padright($vendlen+2, " ") +
                        $vershead.Padright($verslen+2, " ") +
                        $orighead.Padright($origlen+2, " ")

            Set-Content $SWfile $record -Encoding Unicode -force
            
            
                        
            foreach ($entry in $softwarelist) {
                if (!$entry.InstallDate) {
                    $entry.InstallDate = "20000101" 
                }
                if (!$entry.InstallLocation) {
                    $entry.InstallLocation = "n/a" 
                }
                if (!$entry.Version) {
                    $entry.Version = "n/a" 
                }
                $record = $entry.Computer.Padright($complen+2, " ") +
                        $entry.Timestamp.ToString("yyyy-MM-dd HH:mm:ss").Padright($timelen+2, " ") +
                        $entry.InstallDate.Padright($idatlen+2, " ") +
                        $entry.InstallLocation.Padright($iloclen+2, " ") +
                        $entry.Name.Padright($namelen+2, " ") +
                        $entry.Vendor.Padright($vendlen+2, " ") +
                        $entry.Version.Padright($verslen+2, " ") +
                        $entry.Origin.Padright($origlen+2, " ")
                $nrofinstallationsWMIC = $nrofinstallationsWMIC + 1
                Add-Content $SWfile $record -Encoding Unicode
            }
        
        }   
        catch {
            $msg = "Writing software list to dataset $SWfile failed for $myHost"
            Report "I" $msg $StatusObj $Tempfile
            $StatusObj.scripterror = $true
            $errortext = $error[0]
            $scripterrormsg = $msg + $errortext
            
        }
   
    }

    # copy tempfile to definitive file if it has been created (host invokable)
    if (!$StatusObj.scripterror) {
             
       
        $ofile = $ADHC_WmicDirectory + "WMIC_" + $myhost.Replace("-","_") + "_" + $yyyymmdd + ".txt"

        if (Test-Path $ofile) {
            $action = 1
        }
        else {
            $action = 2
        }
        $p = $myname.Split(".")
        $process = $p[0]

        #ncopy inventory analyse file naar WMMIC directory
        $cm1 = & $ADHC_CopyMoveScript $swfile $ofile "MOVE" "REPLACE" "JSON" "WMIC,$process"  

        $cmlist = ConvertFrom-Json $cm1
        foreach ($m in $cmlist.MessageList) {
            $lvl = $m.Level
            $msg = $m.Message
            Report $lvl $msg $StatusObj $Tempfile         
        }

        # copy definitive file to analyses file

        $anafile = $ADHC_WmicDirectory + "Analysis_Copy_" + $myhost.Replace("-","_") + ".txt"
        $cm2 = & $ADHC_CopyMoveScript $ofile $anafile "COPY" "REPLACE" "JSON" "WMIC,$process"  

        $cmlist = ConvertFrom-Json $cm2
        foreach ($m in $cmlist.MessageList) {
               
            $lvl = $m.Level
            $msg = $m.Message
            Report $lvl $msg $StatusObj $Tempfile

        }
        
        $dsnmatch = "WMIC_" + $myhost.Replace("-","_").ToUpper() + "_" + "\d{8}" + ".txt"
        $nrofdsn = ((Get-ChildItem $ADHC_WmicDirectory -File | Select Name,FullName | Where-Object {$_.Name.ToUpper() -match $dsnmatch}) | Measure-Object).Count
    

    }
}
# =============================

catch {
    $StatusObj.scripterror = $true
    $ErrorMessage = $_.Exception.Message
    $FailedItem = $_.Exception.ItemName
    $Dump = $_.Exception.ToString()
}
finally {
    # Init jobstatus file
    $dir = $ADHC_OutputDirectory + $ADHC_Jobstatus
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $p = $myname.Split(".")
    $process = $p[0]
    $jobstatus = $ADHC_OutputDirectory + $ADHC_Jobstatus + $ADHC_Computer + "_" + $Process + ".jst" 
    
    Report "N" " " $StatusObj $Tempfile
    $returncode = 99
        
    if ($StatusObj.scripterror) {
        Report "E" ">>> Script ended abnormally" $StatusObj $Tempfile
        Report "N" " "  $StatusObj $Tempfile
       
        $dt = Get-Date
        $jobline = $ADHC_Computer + "|" + $process + "|" + "9" + "|" + $ScriptVersion + "|" + $dt.ToString("dd-MM-yyyy HH:mm:ss")
        Set-Content $jobstatus $jobline       
        Add-Content $jobstatus "Failed item = $FailedItem"
        Add-Content $jobstatus "Errormessage = $ErrorMessage"
        Add-Content $jobstatus "Dump info = $dump"

        Report "E" "Failed item = $FailedItem" $StatusObj $Tempfile
        Report "E" "Errormessage = $ErrorMessage" $StatusObj $Tempfile
        Report "E" "Dump info = $dump" $StatusObj $Tempfile
        $returncode = 16       
    }
   
    if (($StatusObj.scriptaction) -and ($returncode -eq 99)) {
        Report "W" ">>> Script ended normally with action required" $StatusObj $Tempfile
        Report "N" " "  $StatusObj $Tempfile

        $dt = Get-Date
        $jobline = $ADHC_Computer + "|" + $process + "|" + "6" + "|" + $ScriptVersion + "|" + $dt.ToString("dd-MM-yyyy HH:mm:ss")
        Set-Content $jobstatus $jobline
       
        $returncode = 8
    }

    if (($StatusObj.scriptchange) -and ($returncode -eq 99)) {
        Report "C" ">>> Script ended normally with reported changes, but no action required" $StatusObj $Tempfile
        Report "N" " " $StatusObj $Tempfile
        $dt = Get-Date
        $jobline = $ADHC_Computer + "|" + $process + "|" + "3" + "|" + $ScriptVersion + "|" + $dt.ToString("dd-MM-yyyy HH:mm:ss")
        Set-Content $jobstatus $jobline
       
        $returncode = 4
    }

    if ($returncode -eq 99) {
        Report "I" ">>> Script ended normally without reported changes, and no action required" $StatusObj $Tempfile
        Report "N" " " $StatusObj $Tempfile
        
        $dt = Get-Date
        $jobline = $ADHC_Computer + "|" + $process + "|" + "0" + "|" + $ScriptVersion + "|" + $dt.ToString("dd-MM-yyyy HH:mm:ss")
        Set-Content $jobstatus $jobline 
        $returncode = 0
    }

    try {

        $deffile = $ADHC_OutputDirectory + $ADHC_SoftwareInventory.Directory + $ADHC_SoftwareInventory.Name 
        $CopMov = & $ADHC_CopyMoveScript $TempFile $deffile "MOVE" "REPLACE" $TempFile
    }
    Catch {
        $ErrorMessage = $_.Exception.Message
        $FailedItem = $_.Exception.ItemName
        $Dump = $_.Exception.ToSTring()
        $dt = Get-Date
        $jobline = $ADHC_Computer + "|" + $process + "|" + "9" + "|" + $ScriptVersion + "|" + $dt.ToString("dd-MM-yyyy HH:mm:ss")
        Set-Content $jobstatus $jobline
        Add-Content $jobstatus "Failed item = $FailedItem"
        Add-Content $jobstatus "Errormessage = $ErrorMessage"
        Add-Content $jobstatus "Dump info = $Dump"
        $Returncode = 16       


    }
    Finally {
        $d = Get-Date
        $Datum = " -- Date: " + $d.ToString("dd-MM-yyyy")
        $Tijd = " -- Time: " + $d.ToString("HH:mm:ss") 
        $Scriptmsg = "*** ENDED ***** " + $mypath + " -- PowerShell script " + $MyName + $ScriptVersion + $Datum + $Tijd +$Node
        Report "N" $scriptmsg $StatusObj $deffile
        Report "N" " " $StatusObj $deffile
        Write-Host $scriptmsg
        Exit $Returncode
    }
}
    
