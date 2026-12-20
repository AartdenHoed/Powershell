# Certificaat maken voor PRTG


New-SelfSignedCertificate -Subject "CN=ADHC-2" -DnsName "ADHC-2", "localhost" `
  -NotAfter (Get-Date).AddYears(5) -CertStoreLocation "Cert:\LocalMachine\My" `
  -TextExtension @("2.5.29.19={critical}{text}ca=FALSE")

# Dan exporteren met MMC

& "C:\Program Files (x86)\PRTG Network Monitor\openssl.exe" pkcs12 -in "S:\Sync Gedeeld\Computer\Software\Certificaten\Local Host PRTG.pfx" `
                            -nocerts -nodes -passin pass:zie pw-store -out "S:\Sync Gedeeld\Computer\Software\Certificaten\Local Host PRTG.key"

& "C:\Program Files (x86)\PRTG Network Monitor\openssl.exe" pkcs12 -in "S:\Sync Gedeeld\Computer\Software\Certificaten\Local Host PRTG.pfx" `
                            -clcerts -nokeys -passin pass:zie pw-store -out "S:\Sync Gedeeld\Computer\Software\Certificaten\Local Host PRTG.crt"

# Dan importeren met PRTG certificaat importer