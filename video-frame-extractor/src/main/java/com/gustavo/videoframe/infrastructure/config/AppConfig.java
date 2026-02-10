package com.gustavo.videoframe.infrastructure.config;

import com.gustavo.videoframe.application.gateway.FrameExtractorGateway;
import com.gustavo.videoframe.application.gateway.StorageGateway;
import com.gustavo.videoframe.application.gateway.ZipGateway;
import com.gustavo.videoframe.application.usecase.ProcessVideoUseCase;
import com.gustavo.videoframe.infrastructure.gateway.FFmpegFrameExtractorGateway;
import com.gustavo.videoframe.infrastructure.gateway.JavaZipGateway;
import com.gustavo.videoframe.infrastructure.gateway.S3StorageGateway;
import software.amazon.awssdk.http.urlconnection.UrlConnectionHttpClient;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;

public class AppConfig {

    private final S3Client s3Client;
    private final StorageGateway storageGateway;
    private final FrameExtractorGateway frameExtractorGateway;
    private final ZipGateway zipGateway;
    private final ProcessVideoUseCase processVideoUseCase;

    public AppConfig() {
        this.s3Client = S3Client.builder()
                .region(Region.US_EAST_1)
                .httpClient(UrlConnectionHttpClient.builder().build())
                .build();

        this.storageGateway = new S3StorageGateway(s3Client);
        this.frameExtractorGateway = new FFmpegFrameExtractorGateway();
        this.zipGateway = new JavaZipGateway();
        this.processVideoUseCase = new ProcessVideoUseCase(storageGateway, frameExtractorGateway, zipGateway);
    }

    public ProcessVideoUseCase processVideoUseCase() {
        return processVideoUseCase;
    }
}
