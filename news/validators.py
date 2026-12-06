from pathlib import PurePath

from django.conf import settings
from django.core.exceptions import ValidationError
from PIL import Image, UnidentifiedImageError


_IMAGE_FORMATS = {
    '.bmp': 'BMP',
    '.gif': 'GIF',
    '.jpeg': 'JPEG',
    '.jpg': 'JPEG',
    '.png': 'PNG',
    '.tif': 'TIFF',
    '.tiff': 'TIFF',
    '.webp': 'WEBP',
}


def validate_image_upload(upload):
    if upload.size > settings.MAX_IMAGE_UPLOAD_SIZE_BYTES:
        raise ValidationError(
            'Image exceeds the configured upload size limit.',
            code='max_image_size',
        )

    expected_format = _IMAGE_FORMATS.get(PurePath(upload.name).suffix.lower())
    if expected_format is None:
        raise ValidationError(
            'Unsupported image file type.',
            code='unsupported_image_type',
        )

    image_format = None
    try:
        with Image.open(upload) as image:
            image_format = image.format
            maximum_pixels = Image.MAX_IMAGE_PIXELS
            if (
                maximum_pixels is not None
                and image.width * image.height > maximum_pixels
            ):
                raise ValidationError(
                    'Image dimensions exceed the supported limit.',
                    code='image_dimensions',
                )
            image.verify()
    except (
        Image.DecompressionBombError,
        Image.DecompressionBombWarning,
        OSError,
        UnidentifiedImageError,
        ValueError,
    ) as error:
        raise ValidationError('Upload a valid image.', code='invalid_image') from error
    finally:
        upload.seek(0)

    if image_format != expected_format:
        raise ValidationError(
            'Image content does not match its file type.',
            code='image_type_mismatch',
        )