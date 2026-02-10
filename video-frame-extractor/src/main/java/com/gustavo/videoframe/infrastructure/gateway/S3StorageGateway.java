package com.gustavo.videoframe.infrastructure.gateway;

import com.gustavo.videoframe.application.gateway.StorageGateway;
import com.gustavo.videoframe.domain.exception.StorageException;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;

import java.nio.file.Path;

public class S3StorageGateway implements StorageGateway {

    private static final Logger logger = LogManager.getLogger(S3StorageGateway.class);

    private final S3Client s3Client;

    public S3StorageGateway(S3Client s3Client) {
        this.s3Client = s3Client;
    }

    @Override
    public Path download(String bucket, String key, Path destination) {
        try {
            logger.info("Downloading s3://{}/{} to {}", bucket, key, destination);
            s3Client.getObject(
                    GetObjectRequest.builder()
                            .bucket(bucket)
                            .key(key)
                            .build(),
                    destination
            );
            return destination;
        } catch (Exception e) {
            throw new StorageException("Failed to download s3://" + bucket + "/" + key, e);
        }
    }

    @Override
    public void upload(String bucket, String key, Path file) {
        try {
            logger.info("Uploading {} to s3://{}/{}", file, bucket, key);
            s3Client.putObject(
                    PutObjectRequest.builder()
                            .bucket(bucket)
                            .key(key)
                            .build(),
                    RequestBody.fromFile(file)
            );
        } catch (Exception e) {
            throw new StorageException("Failed to upload to s3://" + bucket + "/" + key, e);
        }
    }
}
