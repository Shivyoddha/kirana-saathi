import io
import json
import os
from pathlib import Path
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from unittest.mock import patch
import uuid
import wave
from server import app

class ProviderTests(unittest.TestCase):
    def test_transient_unavailability_is_retried(self):
        unavailable = urllib.error.HTTPError('https://example.test', 503, 'Unavailable', {}, io.BytesIO())
        with patch.object(app.urllib.request, 'urlopen', side_effect=[unavailable, io.StringIO('{"text":"hello"}')]) as send, patch.object(app.time, 'sleep'):
            self.assertEqual(app.post_json('https://example.test', {}, {}), {'text': 'hello'})
        self.assertEqual(send.call_count, 2)

    def test_persistent_unavailability_has_actionable_error(self):
        errors = [urllib.error.HTTPError('https://example.test', 503, 'Unavailable', {}, io.BytesIO()) for _ in range(3)]
        with patch.object(app.urllib.request, 'urlopen', side_effect=errors) as send, patch.object(app.time, 'sleep'):
            with self.assertRaisesRegex(ValueError, 'temporarily unavailable'):
                app.post_json('https://example.test', {}, {})
        self.assertEqual(send.call_count, 3)


class AnalyticsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.old = app.DB
        app.DB = Path(self.tmp.name) / 'test.db'
        self.env = patch.dict(os.environ, {'GEMINI_API_KEY': ''})
        self.env.start()
        app.init_db()
        self.shop = str(uuid.uuid4())
    def tearDown(self):
        self.env.stop(); app.DB = self.old; self.tmp.cleanup()
    def add(self, text):
        return app.add_conversation(self.shop, text)
    def test_enquiry_is_not_a_sale(self):
        self.add('Customer: Do you have Amul milk?')
        s = app.get_state(self.shop)
        self.assertEqual(s['stats']['sales'], 0)
        self.assertEqual(s['stats']['requests'], 1)
        self.assertEqual(s['stats']['amount'], 0)
    def test_purchase_has_amount_but_no_invented_units(self):
        self.add('Customer: Bought Amul milk and paid ₹60.')
        e = app.get_state(self.shop)['events'][0]
        self.assertEqual((e['kind'], e['amount'], e['quantity']), ('sale', 60, None))
    def test_shared_bill_is_not_duplicated(self):
        self.add('Bought Amul milk and Maggi for ₹90.')
        self.assertTrue(all(e['amount'] is None for e in app.get_state(self.shop)['events']))
    def test_cancellation_is_not_sale(self):
        self.add('I did not buy milk because I do not want it.')
        self.assertEqual(app.get_state(self.shop)['stats']['sales'], 0)
    def test_idempotency_does_not_duplicate_network_retry(self):
        for _ in range(3): app.add_conversation(self.shop, 'Bought milk for ₹60', request_id='same-audio')
        self.assertEqual(app.get_state(self.shop)['stats']['sales'], 1)
    def test_same_words_can_be_two_real_purchases(self):
        self.add('Bought milk for ₹60'); self.add('Bought milk for ₹60')
        self.assertEqual(app.get_state(self.shop)['stats']['sales'], 2)
    def test_exact_evidence_required_and_numbers_sanitized(self):
        text = 'Customer bought milk.'
        e = dict(product='Milk', kind='sale', category='Dairy', evidence='Invented quote', quantity=5, amount=50, confidence='high')
        self.assertEqual(app.validate_events([e], text), [])
        e.update(evidence=text, amount=float('nan'), quantity=-3)
        valid = app.validate_events([e], text)[0]
        self.assertIsNone(valid['amount']); self.assertIsNone(valid['quantity'])
    def test_sample_is_repeatable_not_duplicated(self):
        app.seed(self.shop); first = app.get_state(self.shop)
        app.seed(self.shop); second = app.get_state(self.shop)
        self.assertEqual(first['stats'], second['stats'])
        self.assertEqual(second['stats']['conversations'], 14)
        self.assertEqual(second['stats']['sales'], 6)
        self.assertEqual(second['stats']['amount'], 570)
        self.assertEqual(second['stats']['stockouts'], 3)
    def test_fictional_customers_group_sample_interactions_only(self):
        app.seed(self.shop)
        state = app.get_state(self.shop)
        self.assertEqual(len(state['demo_customers']), 5)
        self.assertEqual(sum(c['interactions'] for c in state['demo_customers']), 14)
        self.assertTrue(all(c['fictional'] for c in state['demo_customers']))
        self.assertEqual(next(c['interactions'] for c in state['demo_customers'] if c['name'] == 'Asha'), 4)
        self.assertEqual(app.get_state(str(uuid.uuid4()))['demo_customers'], [])
    def test_real_interactions_do_not_assign_customer_identities(self):
        self.add('Bought milk for ₹60')
        state = app.get_state(self.shop)
        self.assertEqual(state['demo_customers'], [])
        self.assertEqual(state['conversations'][0]['demo_customer'], '')
    def test_separate_shops_cannot_see_each_other(self):
        self.add('Bought milk for ₹60')
        other = app.get_state(str(uuid.uuid4()))
        self.assertEqual(other['events'], [])
        self.assertEqual(other['stats']['amount'], 0)
    def test_delete_prevents_inflight_audio_from_reappearing(self):
        epoch = app.get_epoch(self.shop)
        app.clear_shop(self.shop)
        with self.assertRaises(ValueError):
            app.add_conversation(self.shop, 'Bought milk for ₹60', epoch=epoch)
        self.assertEqual(app.get_state(self.shop)['conversations'], [])
        self.add('Bought milk for ₹60')
        self.assertEqual(app.get_state(self.shop)['stats']['sales'], 1)
    def test_delete_during_ai_analysis_invalidates_result(self):
        def concurrent_delete(*args):
            app.clear_shop(self.shop)
            return {'events': []}
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'gemini', side_effect=concurrent_delete):
            with self.assertRaises(ValueError): self.add('Bought milk for ₹60')
        self.assertEqual(app.get_state(self.shop)['conversations'], [])
    def test_provider_failure_does_not_fabricate_success(self):
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'gemini', side_effect=ValueError('Unavailable')):
            with self.assertRaises(ValueError): self.add('Bought milk for ₹60')
        self.assertEqual(app.get_state(self.shop)['conversations'], [])

class ApiTests(AnalyticsTests):
    def setUp(self):
        super().setUp()
        self.server = app.ThreadingHTTPServer(('127.0.0.1', 0), app.Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True); self.thread.start()
        self.base = 'http://127.0.0.1:' + str(self.server.server_port)
    def tearDown(self):
        self.server.shutdown(); self.server.server_close(); self.thread.join()
        super().tearDown()
    def req(self, path, data=None, token=None):
        body = json.dumps(data).encode() if data is not None else None
        headers = {'X-Shop-Token': token or self.shop, 'Content-Type': 'application/json'}
        with urllib.request.urlopen(urllib.request.Request(self.base + path, body, headers)) as r: return json.load(r)
    def test_browser_assets_revalidate_after_deployment(self):
        web = Path(self.tmp.name) / 'web'
        web.mkdir()
        (web / 'index.html').write_text('<title>Gemini shop</title>')
        (web / 'main.dart.js').write_text('new app bundle')
        with patch.object(app, 'WEB', web):
            for path in ['/', '/main.dart.js']:
                with urllib.request.urlopen(self.base + path) as response:
                    self.assertEqual(response.status, 200)
                    self.assertEqual(response.headers['Cache-Control'], 'no-cache')
            with urllib.request.urlopen(self.base + '/api/health') as response:
                self.assertEqual(response.headers['Cache-Control'], 'no-store')
    def test_correction_and_exclusion_update_totals(self):
        self.req('/api/conversation', {'text': 'Bought milk for ₹60'})
        event = self.req('/api/state')['events'][0]
        changed = self.req('/api/event', {'id': event['id'], 'kind': 'request'})
        self.assertEqual(changed['stats']['sales'], 0)
        self.assertEqual(changed['stats']['amount'], 0)
        self.assertEqual(changed['events'][0]['reviewed'], 1)
        excluded = self.req('/api/event', {'id': event['id'], 'excluded': True})
        self.assertEqual(excluded['products'], [])
    def test_cannot_correct_another_shop(self):
        self.add('Bought milk for ₹60'); event = app.get_state(self.shop)['events'][0]
        with self.assertRaises(urllib.error.HTTPError) as caught:
            self.req('/api/event', {'id': event['id'], 'kind': 'sale'}, str(uuid.uuid4()))
        self.assertEqual(caught.exception.code, 404)
    def test_delete_preserves_profile(self):
        self.req('/api/profile', {'name': 'My shop', 'products': ['Milk']})
        self.add('Bought milk for ₹60')
        cleared = self.req('/api/clear', {})
        self.assertEqual(cleared['events'], [])
        self.assertEqual(cleared['conversations'], [])
        self.assertEqual(cleared['profile']['name'], 'My shop')
    def test_no_keys_health_and_audio_failure(self):
        self.assertEqual(self.req('/api/health'), {'ok': True, 'transcription': False, 'ai': False})
        with self.assertRaises(urllib.error.HTTPError) as caught:
            self.req('/api/audio', {'audio': 'not real'})
        self.assertEqual(caught.exception.code, 503)
    def test_retry_from_deleted_recording_session_is_rejected(self):
        epoch = app.get_epoch(self.shop)
        self.req('/api/clear', {})
        request = urllib.request.Request(self.base + '/api/audio', b'old audio',
            {'X-Shop-Token': self.shop, 'X-Shop-Epoch': str(epoch), 'Content-Type': 'audio/wav'})
        with self.assertRaises(urllib.error.HTTPError) as caught:
            urllib.request.urlopen(request)
        self.assertEqual(caught.exception.code, 409)
        self.assertEqual(self.req('/api/state')['events'], [])
    def test_token_required(self):
        with self.assertRaises(urllib.error.HTTPError) as caught:
            urllib.request.urlopen(self.base + '/api/state')
        self.assertEqual(caught.exception.code, 400)

    def test_long_report_is_translated_without_truncation(self):
        text = 'Daily report for selected dates. ' * 600
        with patch.object(app, 'gemini', return_value={'text': 'Translated report'}) as provider:
            self.assertEqual(self.req('/api/summary', {'text': text, 'language': 'hi'})['text'], 'Translated report')
            self.assertIn(text.strip(), provider.call_args.args[0])
        self.assertEqual(self.req('/api/summary', {'text': text, 'language': 'en'})['text'], text.strip())

    def audio_request(self, kind='shop', request_id='audio-1'):
        audio = io.BytesIO()
        with wave.open(audio, 'wb') as wav:
            wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(16000)
            wav.writeframes(b'\x00\x00' * 1600)
        request = urllib.request.Request(self.base + '/api/audio', audio.getvalue(), {
            'X-Shop-Token': self.shop, 'Content-Type': 'audio/wav',
            'X-Recording-Kind': kind,
            'X-Request-Id': request_id, 'X-Language': 'hi'})
        with urllib.request.urlopen(request) as response:
            return json.load(response)

    def test_gemini_audio_to_insights_and_retry(self):
        text = 'Customer bought milk for ₹60.'
        event = dict(product='Milk', category='Dairy', kind='sale', quantity=None,
                     amount=60, evidence=text, confidence='high')
        def provider(url, data, headers):
            self.assertEqual(headers['x-goog-api-key'], 'test')
            self.assertFalse(data['store'])
            if isinstance(data['input'], list):
                self.assertEqual(data['input'][1]['mime_type'], 'audio/wav')
                return {'output_text': json.dumps({'text': text})}
            return {'steps': [{'type': 'model_output', 'content': [
                {'type': 'text', 'text': json.dumps({'events': [event]})}]}]}
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'post_json', side_effect=provider):
            self.assertEqual(self.audio_request()['events'], 1)
            self.assertTrue(self.audio_request()['duplicate'])
        state = self.req('/api/state')
        self.assertEqual(state['stats']['amount'], 60)
        self.assertEqual(state['stats']['sales'], 1)
        self.assertEqual(state['conversations'][0]['source'], 'gemini:gemini')

    def test_gemini_setup_and_silence_do_not_create_insights(self):
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'gemini', return_value={'text': 'My shop'}):
            self.assertEqual(self.audio_request(kind='setup')['text'], 'My shop')
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'gemini', return_value={'text': ''}):
            self.assertEqual(self.audio_request()['events'], 0)
        self.assertEqual(self.req('/api/state')['conversations'], [])

    def test_gemini_audio_requires_key(self):
        with self.assertRaises(urllib.error.HTTPError) as caught:
            self.audio_request()
        self.assertEqual(caught.exception.code, 503)

    def test_gemini_audio_failure_does_not_save_a_conversation(self):
        with patch.dict(os.environ, {'GEMINI_API_KEY': 'test'}), patch.object(app, 'gemini', side_effect=ValueError('Provider unavailable')):
            with self.assertRaises(urllib.error.HTTPError) as caught:
                self.audio_request()
        self.assertEqual(caught.exception.code, 400)
        self.assertEqual(self.req('/api/state')['conversations'], [])

if __name__ == '__main__': unittest.main()
