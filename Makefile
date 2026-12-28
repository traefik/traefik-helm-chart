.PHONY: lint test snapshots test-changelog check-renovate vks-acd test-vks-acd

IMAGE_CHART_TESTING=quay.io/helmpack/chart-testing:v3.15.0

snapshots:
	@mkdir -p hub-manager/tests/__snapshot__
	@mkdir -p traefik/tests/__snapshot__

test: snapshots
	./hack/test.sh

test-ns:
	./hack/check-ns.sh

test-changelog:
	./hack/test-changelog.sh

check-renovate:
	./hack/check-renovate-hints.sh

vks-acd:
	mise exec -- ./hack/vks-acd.sh

test-vks-acd:
	mise exec -- ./hack/test-vks-acd.sh

lint:
	docker run ${DOCKER_ARGS} --env GIT_SAFE_DIR="true" --entrypoint /bin/sh --rm -v $(CURDIR):/charts -w /charts $(IMAGE_CHART_TESTING) /charts/hack/ct.sh lint

docs:
	mise exec -- helm-docs -o VALUES.md

# $ helm plugin install https://github.com/helm-unittest/helm-unittest.git
# To launch only one test
# $ helm unittest -f 'tests/oci-config_test.yaml' traefik
test-%:
	docker run ${DOCKER_ARGS} --network=host --env GIT_SAFE_DIR="true" --entrypoint /bin/sh --rm -v $(CURDIR):/charts -v $(HOME)/.kube:/root/.kube -w /charts $(IMAGE_CHART_TESTING) /charts/hack/ct.sh $*

schema:
	cd hub-manager && mise exec -- schema --use-helm-docs
	cd traefik && mise exec -- schema --use-helm-docs

changelog:
	@echo "== Updating Changelogs..."
	@mise exec -- helm-changelog --update
# helm-changelog rewrites every chart in the repository, golden test fixtures included.
	@git checkout -- .github/fixtures
	@./hack/changelog.sh
	@mise exec -- ./hack/vks-acd.sh
	@echo "== Updating finished"
