"""Unit tests for the TicketDesk Lambda thumbnail generator."""

import io
import unittest
from unittest.mock import MagicMock

import handler


class LambdaThumbnailTests(unittest.TestCase):
    def test_build_thumbnail_key_matches_backend_convention(self):
        src = "uploads/42/abc-screenshot.png"
        self.assertEqual(
            handler.build_thumbnail_key(src),
            "thumbnails/42/abc-screenshot.png.png",
        )

    def test_process_record_skips_keys_outside_uploads_prefix(self):
        mock_s3 = MagicMock()
        event = {
            "s3": {
                "bucket": {"name": "test-bucket"},
                "object": {"key": "thumbnails/42/already-thumb.png"},
            }
        }
        result = handler.process_record(event, client=mock_s3)
        self.assertEqual(result["status"], "skipped")
        mock_s3.get_object.assert_not_called()
        mock_s3.put_object.assert_not_called()

    def test_process_record_skips_unsupported_content_type(self):
        mock_s3 = MagicMock()
        mock_s3.get_object.return_value = {
            "ContentType": "application/pdf",
            "Body": io.BytesIO(b"%PDF-1.4"),
        }
        event = {
            "s3": {
                "bucket": {"name": "test-bucket"},
                "object": {"key": "uploads/1/report.pdf"},
            }
        }
        result = handler.process_record(event, client=mock_s3)
        self.assertEqual(result["status"], "skipped")
        self.assertEqual(result["reason"], "unsupported_content_type")
        mock_s3.put_object.assert_not_called()


if __name__ == "__main__":
    unittest.main()
