# PCB Kartoteka 0.11.1 third-party notices

The PCB Kartoteka product license is in [LICENSE](../LICENSE). Third-party software, fonts and other materials retain their own licenses. The versions and notices accompanying the four Linux/amd64 image manifests are listed in [components.json](components.json). The [image SBOMs](../sbom/) give the installed package inventory. The original component authors retain their copyright.

| Component group | License materials |
|---|---|
| Alpine packages and runtime utilities | [Exact package and source recipe index](components.json), [package notices](alpine/), [GPL, LGPL, MPL and other full license texts](common/) |
| CPython, PostgreSQL and nginx with loadable modules | [Runtime notices](runtimes/) |
| Python packages and bundled native code | [Python distribution notices](python-distributions/), [Pillow dependency notices](pillow-native/), [upstream wheel SBOMs](../sbom/upstream-wheels/) |
| JavaScript and JetBrains Mono webfonts | [npm notices](npm/). The JetBrains Mono files are distributed under SIL Open Font License 1.1. |
| Rust dependencies | [Crate notices](rust-dependencies/), including the matching upstream wheel SBOMs and nginx ACME build dependency records referenced in the index |

The frontend attribution index covers the npm production lockfile closure. It includes adapter packages used on platforms other than the browser. The image SBOM includes the browser-payload packages confirmed in the shipped frontend. The exact wheel SBOMs from upstream retain the scope defined by each maintainer. The Alpine attribution index includes packages present in delivered lower OCI layers as well as the final installed versions. Virtual dependency markers identify package groups.

The backend SBOM records libuv, LibYAML, llhttp and http-parser under the Python distributions that include their machine code. The upstream [bcrypt build dependency SBOM](../sbom/bcrypt-source-closure.cdx.json) covers the exact Cargo lockfile, including packages for build tooling and other target platforms. The corresponding index links to crate notices and source checksums.

## Corresponding source

Obtain `pcb-kartoteka-0.11.1-oss-corresponding-source.tar.gz` alongside the release images or from the same authorized distribution channel. Verify its SHA-256 digest `a238afc12ca70c9daf704e621f06d5cbcbfe708188004d6c9d387a81ff98770b`. It contains upstream archives, applicable patches and build recipes. The archive's source index identifies component origin, version and recipe reference. Where applicable, replace a shared library through the container's normal dynamic linking mechanism and retain its library license and ABI compatibility.

The source archive contains third-party source under its original terms. Access to it is independent of the product source and any application login.

Cython 3.1.8 supplies runtime support for the backend and Activity native extension modules. [Cython license](cython-3.1.8/LICENSE.txt)
