# PostgreSQL imported-symbol manifests

Each `postgres-MAJOR.x86_64.imports` file is the complete set of undefined
dynamic symbols in the `postgres` executable built by the CI workflow.  The
symbol version is intentionally retained: `foo@COMPATCOLL_1.0` and
`foo@GLIBC_2.x` are different contracts.

The workflow follows the supported-major discovery used by aws/pgactive: it
reads <https://www.postgresql.org/versions.json>, checks out each supported
`REL_MAJOR_STABLE` branch, and builds it on Amazon Linux 2.  A new supported
major therefore fails until its initial manifest is reviewed and committed.

To update a manifest, run the workflow, download its
`postgres-symbol-manifest-MAJOR` artifact, review the complete diff, and
replace the corresponding file.  Do not accept an added locale-sensitive
`@GLIBC_*` import; add the function to the compatcollation map first.

The initial manifests were generated from these PostgreSQL commits:

| Major | Commit |
|---|---|
| 15 | `75785fb8be3c8ccc960cdfd5ab2ff30bf2952b51` |
| 16 | `24a4861952156536ca3ceaaa098ee118428f3a52` |
| 17 | `37d5feeb87f5cea9e3acbdc9cef74e6ef582136e` |
| 18 | `42d3d780a139e5736b54046c1787f983a868e5c2` |
| 19 | `b9d324d9ae371da31dd119527555078e3b308dbd` |

On this CI-only branch, the PostgreSQL 18 and 19 jobs deliberately report
`strftime_l@GLIBC_2.3`: the policy check requires `COMPATCOLL_1.0`.  This is
the gap fixed by awslabs/compat-collation-for-glibc#10 for the 2.17 package;
the equivalent version-map change must be combined with this proposal before
those jobs can pass.  After doing that, update the two manifest lines as part
of the same change.
