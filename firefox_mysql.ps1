# ==========================================
# Firefox DOM Receiver -> CSV & Local MySQL
# Listens on: http://localhost:8765/
# Filter: Numbers (0-9) and Dots (.) ONLY
# ==========================================

# Load MySQL .NET Driver
$MySqlDllPath = "C:\TextExtractor\MySql.Data.dll"
if (!(Test-Path $MySqlDllPath)) {
    Write-Error "MySql.Data.dll not found at $MySqlDllPath."
    exit
}
Add-Type -Path $MySqlDllPath

# --- MySQL Configuration ---
$DbServer   = "localhost"
$DbPort     = "3306"
$DbName     = "ocr_db"
$DbUser     = "root"          # <-- Change to your MySQL username
$DbPass     = "" # <-- Change to your MySQL password
$ConnString = "Server=$DbServer;Port=$DbPort;Database=$DbName;Uid=$DbUser;Pwd=$DbPass;"

# Test MySQL Connection
try {
    $testConn = New-Object MySql.Data.MySqlClient.MySqlConnection($ConnString)
    $testConn.Open()
    $testConn.Close()
    Write-Host "MySQL connected successfully!" -ForegroundColor Green
}
catch {
    Write-Error "MySQL Connection Failed: $_"
    exit
}

# CSV Configuration
$OutputFolder = "C:\TextExtractor\Output"
$CsvFile      = Join-Path $OutputFolder "extracted_text.csv"
New-Item -ItemType Directory -Force -Path $OutputFolder | Out-Null

if (!(Test-Path $CsvFile)) {
    '"Timestamp","ExtractedValue"' | Set-Content -Path $CsvFile -Encoding UTF8
}

function Save-ToMySQL {
    param([string]$Timestamp, [string]$CleanValue)
    try {
        $conn = New-Object MySql.Data.MySqlClient.MySqlConnection($ConnString)
        $conn.Open()

        $cmd = $conn.CreateCommand()
        $cmd.CommandText = "INSERT INTO extracted_numbers (captured_at, extracted_value) VALUES (@ts, @val)"
        [void]$cmd.Parameters.AddWithValue("@ts", $Timestamp)
        [void]$cmd.Parameters.AddWithValue("@val", $CleanValue)
        [void]$cmd.ExecuteNonQuery()

        $conn.Close()
        $conn.Dispose()
    }
    catch {
        Write-Warning "MySQL Insert Error: $_"
    }
}

# Start Local HTTP Listener
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:8765/")
$listener.Start()

$lastValue = ""
Write-Host "Listening for Firefox DOM data on http://localhost:8765/ ..." -ForegroundColor Cyan
Write-Host "Press CTRL+C to stop.`n" -ForegroundColor Yellow

try {
    while ($listener.IsListening) {
        $context  = $listener.GetContext()
        $request  = $context.Request
        $response = $context.Response

        # Allow Cross-Origin requests (CORS) from your webpage in Firefox
        $response.Headers.Add("Access-Control-Allow-Origin", "*")
        $response.Headers.Add("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
        $response.Headers.Add("Access-Control-Allow-Headers", "Content-Type")

        if ($request.HttpMethod -eq "OPTIONS") {
            $response.StatusCode = 200
            $response.Close()
            continue
        }

        if ($request.HttpMethod -eq "POST") {
            $reader = New-Object System.IO.StreamReader($request.InputStream, $request.ContentEncoding)
            $rawText = $reader.ReadToEnd()
            $reader.Close()
            # Write-Host "[$rawText]" -ForegroundColor Green

            # Keep ONLY numbers (0-9) and dots (.), strip 'x' and spaces
            $cleanValue = ($rawText -replace '[^0-9.]', '').Trim('.')

            #if ($cleanValue -and $cleanValue -ne $lastValue) {
                $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

                # 1. Save to CSV
                 # [PSCustomObject]@{
                     # Timestamp      = $timestamp
                     # ExtractedValue = $cleanValue
                 # } | Export-Csv -Path $CsvFile -Append -NoTypeInformation -Encoding UTF8

                # 2. Save to MySQL
                Save-ToMySQL -Timestamp $timestamp -CleanValue $cleanValue

                # Write-Host "[$timestamp] Saved: $cleanValue (Raw: $($rawText.Trim()))" -ForegroundColor Green
                $lastValue = $cleanValue
           # }
        }

        $response.StatusCode = 200
        $buffer = [System.Text.Encoding]::UTF8.GetBytes("OK")
        $response.OutputStream.Write($buffer, 0, $buffer.Length)
        $response.Close()
    }
}
finally {
    $listener.Stop()
}