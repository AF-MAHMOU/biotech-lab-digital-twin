# Archived: Bootstrap Fix for Owner Account

> **Note**: This document is archived for historical reference. The bootstrap issue described here was specific to an older version of the application. For current information, see:
> - [Security and Permissions Guide](./SECURITY_PERMISSIONS_GUIDE.md) - Organization Management and Owner Setup
> - [Firebase Authentication Troubleshooting](./FIREBASE_AUTH_TROUBLESHOOTING.md)

---

# Bootstrap Fix for Owner Account (Historical)

This document described a bootstrap issue with the owner account setup. The application now uses a multi-organization structure where roles are managed per-organization.

## Current System

In the current multi-organization system:
- Users don't have global roles
- Roles are assigned per-organization
- Organization owners are set when creating organizations
- No bootstrap deadlock exists

## Setting Up Organization Owners

Organization owners are automatically assigned when:
1. User creates a new organization (becomes owner of that org)
2. Existing owner/admin promotes a user to owner role

See [Security and Permissions Guide](./SECURITY_PERMISSIONS_GUIDE.md) for details.

---

**This fix is no longer applicable to the current system architecture.**
