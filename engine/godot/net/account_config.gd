extends RefCounted

## Set to the deployed HTTPS origin before releasing Accounts-1.
## Empty keeps the existing game operational while deployment is prepared.
const URL := ""
const CERTIFICATE_PEM := ""
const SERVER_NAME := "accounts.tyrants.invalid"
