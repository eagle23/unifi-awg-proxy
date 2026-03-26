DOCKER_IMAGE := awg-proxy-builder
OUTPUT_DIR   := output

.PHONY: build clean

build:
	docker build -t $(DOCKER_IMAGE) .
	mkdir -p $(OUTPUT_DIR)
	docker rm -f awg-proxy-extract 2>/dev/null || true
	docker create --name awg-proxy-extract $(DOCKER_IMAGE) /awg-proxy
	docker cp awg-proxy-extract:/awg-proxy $(OUTPUT_DIR)/awg-proxy
	docker rm -f awg-proxy-extract
	@echo ""
	@echo "=== Build complete ==="
	@file $(OUTPUT_DIR)/awg-proxy
	@ls -lh $(OUTPUT_DIR)/awg-proxy

clean:
	rm -rf $(OUTPUT_DIR)/*
	docker rmi $(DOCKER_IMAGE) 2>/dev/null || true
