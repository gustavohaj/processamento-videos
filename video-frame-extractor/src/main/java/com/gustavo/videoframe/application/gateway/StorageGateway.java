package com.gustavo.videoframe.application.gateway;

import java.nio.file.Path;

public interface StorageGateway {

    Path download(String bucket, String key, Path destination);

    void upload(String bucket, String key, Path file);
}
