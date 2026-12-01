# Antares PPA

APT repository for [Antares SQL](https://github.com/antares-sql/antares), served from GitHub Pages.

## Add PPA source

```shell
curl https://antares-sql.github.io/antares-ppa/key.gpg | sudo gpg --dearmor -o /etc/apt/trusted.gpg.d/antares.gpg
sudo curl -s --compressed -o /etc/apt/sources.list.d/antares.list https://antares-sql.github.io/antares-ppa/list_file.list
```

## Install Antares

```shell
sudo apt update
sudo apt install antares
```

## How it works

The `.deb` packages are **not** stored in this repository. The workflow
[`publish.yml`](.github/workflows/publish.yml) downloads them from the latest stable
release of `antares-sql/antares`, builds and signs the APT indexes
([`scripts/build-repo.sh`](scripts/build-repo.sh)) and deploys everything to GitHub Pages
as a Pages artifact.

It runs when:

- a stable release is published in `antares-sql/antares` (`repository_dispatch`, see [`extras/notify-ppa.yml`](extras/notify-ppa.yml));
- it is started manually from the Actions tab (optionally with a specific tag);
- every day, as a fallback, only if a newer stable release exists;
- the scripts in this repository change.

### Setup

- **Settings → Pages → Source**: `GitHub Actions`.
- **Secrets** of this repository:
  - `GPG_PRIVATE_KEY`: `gpg --armor --export-secret-keys <KEY_ID>`
  - `GPG_PASSPHRASE`: passphrase of the key (if any)
- **Secret** `PPA_DISPATCH_TOKEN` in `antares-sql/antares` and the workflow `extras/notify-ppa.yml` copied there.

`KEEP_RELEASES` in the workflow sets how many stable versions are published (default 1).
Mind the 1 GB limit of GitHub Pages sites: each version is ~270 MB (amd64, arm64, armv7l).
