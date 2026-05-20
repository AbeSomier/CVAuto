#Create the folder if it does not already exist
if (-not (Test-Path "C:\CareViewAutomation")) {New-Item -Path "C:\CareViewAutomation" -ItemType Directory | Out-Null}

#Create the task if it doesn't already exist
if (-not (Get-ScheduledTask -TaskName "CareViewAutomation" -ErrorAction SilentlyContinue)) {
    $TaskName = "CareViewAutomation"
    $Action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument '-ExecutionPolicy Bypass C:\CareViewAutomation\CareViewAutomation.ps1'
    $Trigger1 = New-ScheduledTaskTrigger -AtLogOn
    $Trigger2 = New-ScheduledTaskTrigger -Once -At 01:00 -RepetitionInterval (New-TimeSpan -Minutes 3)
    $Principal = New-ScheduledTaskPrincipal -GroupID "Builtin\USERS" -RunLevel Highest
    $Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

    Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger @($Trigger1, $Trigger2) -Principal $Principal -Settings $Settings -Force
}

#Create the script file without running it
if (-not (Test-Path "C:\CareViewAutomation\CareViewAutomation.ps1")) {
@'

#Hides the PowerShell Window (Will still apear for a split second)
#<# 
#Exit if Citrix is already running.
if (Get-Process wfica32 -ErrorAction SilentlyContinue) {exit}

#Exit if logged in user is not a CareView User
if ($env:USERNAME -notlike "careview*") {exit}

#Check if encrypted credentials already exist. If not, create them. Creating requires manual input of username and password but only has to be done once. 
if (-not (Test-Path "C:\CareViewAutomation\epr-creds.xml")) {

    #Sets the filepath of where the encrypted credentials will be saved
    $CredPath = "C:\CareViewAutomation\epr-creds.xml"

    #Prompts user to type in the credentials for the CareView application (NOT the AD Username and Password) and stores it as a variable
    $Cred = Get-Credential

    #Exports those encrypted credentials to the filepath we specified
    $Cred | Export-Clixml -Path $CredPath
}

#Loads encrypted stored credentials
$Cred = Import-Clixml -Path "C:\CareViewAutomation\epr-creds.xml"

#Check if Selenium Module is loaded. If not, loads it.
if (-not (Get-Module Selenium)) {

    # Check if Selenium is installed. If not, installs it.
    if (-not (Get-Module Selenium -ListAvailable)) {Install-Module Selenium -Scope CurrentUser -Force}

    #Load Selenium Module
    Import-Module Selenium
}

#Gets the current version of Edge and stores it as a variable
$EdgeVersion = (Get-Item "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe").VersionInfo.ProductVersion

#Check if the msedgedriver is present. If not, gets it.
if (-not (Test-Path "C:\CareViewAutomation\msedgedriver.exe")) {

    #Download the zip containing the driver from Microsoft and put it in the C:\CareViewAutomation
    Start-BitsTransfer -Source "https://msedgedriver.microsoft.com/$EdgeVersion/edgedriver_win64.zip" -Destination "C:\CareViewAutomation\edgedriver_win64.zip"

    #Only runs this part if the Zip downloaded successfully
    if (Test-Path "C:\CareViewAutomation\edgedriver_win64.zip") {

        #Stop any existing msedgedriver processes
        Get-Process msedgedriver -ErrorAction SilentlyContinue | Stop-Process -Force
        
        #Extract the Zip File
        Expand-Archive -Path "C:\CareViewAutomation\edgedriver_win64.zip" -DestinationPath "C:\CareViewAutomation" -Force
        
        #Removes the Zip file
        Remove-Item "C:\CareViewAutomation\edgedriver_win64.zip"
    }
}

#Gets the current version of the Edge Web Driver and stores it as a variable
$EdgeWebDriverVersion = (Get-Item "C:\CareViewAutomation\msedgedriver.exe").VersionInfo.ProductVersion

#If the driver is a different version to the browser, get the correct version.
if ($EdgeVersion -ne $EdgeWebDriverVersion) {

    #Download the zip containing the driver from Microsoft and put it in the C:\CareViewAutomation
    Start-BitsTransfer -Source "https://msedgedriver.microsoft.com/$EdgeVersion/edgedriver_win64.zip" -Destination "C:\CareViewAutomation\edgedriver_win64.zip"

    #Only runs this part if the Zip downloaded successfully
    if (Test-Path "C:\CareViewAutomation\edgedriver_win64.zip") {

        #Stop any existing msedgedriver processes
        Get-Process msedgedriver -ErrorAction SilentlyContinue | Stop-Process -Force
        
        #Extract the Zip File
        Expand-Archive -Path "C:\CareViewAutomation\edgedriver_win64.zip" -DestinationPath "C:\CareViewAutomation" -Force
        
        #Removes the Zip file
        Remove-Item "C:\CareViewAutomation\edgedriver_win64.zip"
    }
}

#Stop all Edge Sessions
Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force

#Stores the location of the driver as a variable
$DriverFolder = "C:\CareViewAutomation"

#Creates a service for the Edge driver using Selenium and the exe.
$service = [OpenQA.Selenium.Edge.EdgeDriverService]::CreateDefaultService(
    $DriverFolder,
    "msedgedriver.exe"
)

#Creates Edge browser options object using Selenium
$options = New-Object OpenQA.Selenium.Edge.EdgeOptions

#Creates the automation Window using Selenium and the Service Variable and Options Variable we created earlier
$Driver = New-Object OpenQA.Selenium.Edge.EdgeDriver($service, $options)

#Launches the automation Window and sets the window to maximise (But not full screen)
$Driver.Manage().Window.Maximize()

#Waits for one second
Start-Sleep 1

#Loads the Windows Forms Assembly to allow for keypresses
Add-Type -AssemblyName System.Windows.Forms

#Sends F11 to make the browser full screen
[System.Windows.Forms.SendKeys]::SendWait("{F11}")

#Sets a timeout for the automated browser window
$Driver.Manage().Timeouts().ImplicitWait = [System.TimeSpan]::FromSeconds(10)

#Makes the Automated browser window go to the CareView URL
$Driver.Navigate().GoToUrl("http://epr.mkhospital.nhs.uk/Citrix/Supportweb/#")

#Finds the username textbox and stores it as a variable
$username = $Driver.FindElement([OpenQA.Selenium.By]::Name("username"))

#Finds the password textbox and stores it as a variable
$password = $Driver.FindElement([OpenQA.Selenium.By]::Name("password"))

#Inputs the stored username that we got from our encrypted credentials file
$username.SendKeys($Cred.UserName)

#Inputs the stored password that we got from our encrypted credentials file
$password.SendKeys($Cred.GetNetworkCredential().Password)

#Finds the Login button and stores it as variable
$loginButton = $Driver.FindElement([OpenQA.Selenium.By]::Id("loginBtn"))

#Clicks the login button using the variable we created
$loginButton.Click()

#Finds the icon for the CareView application on the storefront and stores that element as a variable
$appIcon = $Driver.FindElement(
    [OpenQA.Selenium.By]::CssSelector("img[alt='CareView P0485']")
)

#Clicks the icon using the variable we created earlier
$appIcon.Click()

#Set a Timeout for Citrix to 60 seconds
$Timeout = 60

#Start a Stopwatch
$Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

#Only run everything in the While Loop while Citrix is NOT active
while (-not (Get-Process "wfica32" -ErrorAction SilentlyContinue)) {

    #Wait 1 seconds
    Start-Sleep -Seconds 1

    #Only run the below if the current stopwatch time is greater than the Timeout time (60 seconds) 
    if ($Stopwatch.Elapsed.TotalSeconds -ge $Timeout) {

        #Break out of the While loop and move onto the next line
        break
    }
}

#Stop all Edge Sessions
Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force

#Exit the Selenium Session
$Driver.Quit()

#Discard the Selenium Session
$Driver.Dispose()
'@ | Set-Content -Path "C:\CareViewAutomation\CareViewAutomation.ps1" -Encoding UTF8
}
Start-ScheduledTask "CareViewAutomation"