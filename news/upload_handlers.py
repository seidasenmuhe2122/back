from django.conf import settings
from django.core.exceptions import RequestDataTooBig
from django.core.files.uploadhandler import FileUploadHandler


class ImageUploadSizeLimitHandler(FileUploadHandler):
    def __init__(self, request=None):
        super().__init__(request)
        self.uploaded_bytes = 0

    def receive_data_chunk(self, raw_data, start):
        self.uploaded_bytes += len(raw_data)
        if self.uploaded_bytes > settings.MAX_IMAGE_UPLOAD_SIZE_BYTES:
            raise RequestDataTooBig('Image upload exceeds the configured size limit.')
        return raw_data

    def file_complete(self, file_size):
        return None