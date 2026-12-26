# The install page and its checksum (for whoever publishes)

`docs/install.md` is read by people who install Grassfield; what follows is for the person who publishes a version.

- The repository is at https://packages.grassfield.site, signed with the key E4921A382C349308BAA50D2F44C31B5D862EBEFA (ADR-0043 h, owner
  decisions of 2026-11-04 and 2026-11-05). The only channel is beta, its latest release candidate; the script installs from it by default and
  refuses `--channel stable` while stable is empty.
- **The checksum** of the page is that of the script rendered from the tree's `packaging/pacman/repository.conf` and `VERSION`
  (`just render-install`). After any change of the template, the conf or VERSION: render it again, `sha256sum` it, write the sum in both
  languages of the page, and give the same sum to the site's Download page with the version it belongs to. The page, the site and the
  host must agree when a version is out; between two versions the page follows the tree and the host still serves the last version.
- The site's Download page gives the commands, the requirements, the key's fingerprint and the checksum since 2026-11-05. The site stays
  out of the search engines, and the legal review (gate D1c) stays mandatory before any public announcement.
