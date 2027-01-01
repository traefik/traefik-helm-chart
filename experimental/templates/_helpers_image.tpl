{{/*
Image + version resolution: the single source of truth for the workload
container image and the version guard (traefik-helm-chart#1884 / #1885).
Semver math lives in _lib_semver.tpl; the NOTES warning in _helpers_notes.tpl;
the hard-fail guard in _helpers_validate.tpl.
*/}}

{{/*
Effective traefik container image. Explicit `image:` wins; else the Hub default
(when a `traefik.hub` block is set) or Proxy default (`docker.io/traefik:<appVersion>`).
*/}}
{{- define "traefik.imageName" -}}
{{- $default := printf "docker.io/traefik:%s" .Chart.AppVersion -}}
{{- if include "traefik.hubEnabled" . -}}
  {{- $default = include "traefik.hubImageDefault" . -}}
{{- end -}}
{{- .Values.image | default $default -}}
{{- end -}}

{{/*
Tag portion of an image ref: part after the last ':' in the name segment,
'@digest' suffix stripped. Empty for digest-only refs. Input: the image string.
*/}}
{{- define "traefik.imageTag" -}}
{{- $ref := (split "@" (. | default ""))._0 -}}
{{- $nameTag := last (splitList "/" $ref) -}}
{{- $parts := splitList ":" $nameTag -}}
{{- if gt (len $parts) 1 -}}{{- last $parts -}}{{- end -}}
{{- end -}}

{{/*
Effective Traefik Proxy version, for version-based defaults. A Hub image maps to
the Proxy it embeds (keep in sync with the stable chart's traefik.proxyVersionFromHub);
a non-semver Proxy tag resolves to the chart appVersion.
*/}}
{{- define "traefik.proxyVersion" -}}
{{- $tag := include "traefik.imageTag" (include "traefik.imageName" .) | replace "latest-" "" | replace "experimental-" "" -}}
{{- $isSemver := regexMatch "^v?[0-9]+\\.[0-9]+\\.[0-9]+" $tag -}}
{{- if include "traefik.hubEnabled" . -}}
  {{- $v := "v3.7.22" -}}
  {{- if $isSemver -}}
    {{- if semverCompare "<v3.21.1-0" $tag -}}{{- $v = "v3.7.12" -}}
    {{- else if semverCompare "<v3.21.7-0" $tag -}}{{- $v = "v3.7.14" -}}
    {{- else if semverCompare "<v3.21.15-0" $tag -}}{{- $v = "v3.7.17" -}}
    {{- else if semverCompare ">=v3.22.0-0 <v3.22.0-rc.2" $tag -}}{{- $v = "v3.8.0-rc.1" -}}
    {{- else if semverCompare ">=v3.22.0-rc.2" $tag -}}{{- $v = "v3.8.2" -}}
    {{- end -}}
  {{- end -}}
  {{- $v -}}
{{- else -}}
  {{- ternary $tag .Chart.AppVersion $isSemver -}}
{{- end -}}
{{- end -}}

{{/*
Guarded version context as YAML: {version, tag, min, max, label, isHub, skip}.
`skip` is true for a digest-pinned ref with no parseable tag (a digest carries no
version) and for a non-semver Proxy tag, so the guard doesn't guess; a non-semver
Hub tag is treated as latest in-range (v3.99), per legacy chart.
*/}}
{{- define "traefik.versionContext" -}}
{{- $ann := .Chart.Annotations -}}
{{- $imageRef := include "traefik.imageName" . -}}
{{- $tag := include "traefik.imageTag" $imageRef -}}
{{- $digestNoTag := and (contains "@" $imageRef) (eq $tag "") -}}
{{- if include "traefik.hubEnabled" . -}}
  {{- $v := $tag -}}
  {{- if not (regexMatch "v[0-9]+\\.[0-9]+\\.[0-9]+" (default "" $v)) -}}{{- $v = "v3.99" -}}{{- end -}}
  {{- dict "version" $v "tag" (default "v3.99" $tag) "min" (index $ann "traefik.io/hub-min-version") "max" (index $ann "traefik.io/hub-max-version") "label" "Traefik Hub image tag" "isHub" true "skip" $digestNoTag | toYaml -}}
{{- else -}}
  {{- $raw := $tag | default .Chart.AppVersion -}}
  {{- $v := $raw | replace "latest-" "" | replace "experimental-" "" -}}
  {{- dict "version" $v "tag" $raw "min" (index $ann "traefik.io/proxy-min-version") "max" (index $ann "traefik.io/proxy-max-version") "label" "image tag" "isHub" false "skip" (or $digestNoTag (not (regexMatch "^v?[0-9]+\\.[0-9]+\\.[0-9]+" $v))) | toYaml -}}
{{- end -}}
{{- end -}}
