# Windows release signing

This is a local release preparation step. The current GitHub workflows still build unsigned packages. Keep signed builds out of the unsigned upload workflow.

Use a reviewed clean checkout on a dedicated Windows signing machine. Verify the launcher rebuild against the tagged source first. Use the Windows SDK SignTool and a publicly trusted code-signing certificate with an accessible private key in CurrentUser\My. Keep keys outside the repository. Set the three environment variables below to the absolute SignTool path, certificate thumbprint and provider's RFC 3161 endpoint.

~~~powershell
python .release/sign_windows.py --signtool "$env:SIGNTOOL" --thumbprint "$env:SIGNING_THUMBPRINT" --timestamp "$env:RFC3161_URL" --out dist/signed
~~~

Use a new output directory. Both menu variants are generated first. The tool signs the four PowerShell scripts, EXE and DLL with SHA-256, requires a timestamp and checks Windows trust. It refreshes the DLL recipe, both updater manifests and the ZIP checksums. Only the completed pair is moved into the output directory. An error stops the build. Never transform signed files with the No-Artwork generator.

## Release gate

1. On a clean Windows test profile, download both candidates to NTFS. Check each ZIP against its expected SHA-256. Confirm the Zone.Identifier stream contains ZoneId=3. Extract each into its own folder with Windows Explorer.
2. Run the following from the reviewed checkout in Windows PowerShell 5.1 for each extracted ScarletDawn-Local-Builder folder.

~~~powershell
./.release/check_signed_bundle.ps1 -Bundle "$env:EXTRACTED_BUNDLE" -Thumbprint "$env:SIGNING_THUMBPRINT"
~~~

3. Require both checks to pass. Verify the first launch, settings, automatic update and user artwork on a clean profile. A valid certificate chain can still trigger a first-use publisher prompt. A hidden prompt or a blocked menu fails the release gate. Keep Windows security controls enabled.
4. Before public rollout, configure release automation to attest and upload these exact verified ZIPs and SHA256SUMS.txt together. Regenerating them on the Linux publish runner would discard the signatures.

See [PowerShell signing](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_signing?view=powershell-5.1) and [SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool).
