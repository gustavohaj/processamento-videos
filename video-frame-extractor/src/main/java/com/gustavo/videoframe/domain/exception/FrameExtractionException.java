package com.gustavo.videoframe.domain.exception;

public class FrameExtractionException extends RuntimeException {

    public FrameExtractionException(String message) {
        super(message);
    }

    public FrameExtractionException(String message, Throwable cause) {
        super(message, cause);
    }
}
