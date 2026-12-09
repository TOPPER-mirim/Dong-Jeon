"""video_frames.py 장면 고르기 테스트 (가짜 스크롤 화면으로 확인)

python data/scripts/test_video_frames.py
필요: pip install opencv-python-headless numpy pillow
"""
import os
import sys
import unittest

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_frames as vf  # noqa: E402

W, H = 360, 800  # 휴대폰 화면 비율 (9:20)
HEADER, FOOTER = 90, 110  # 고정 제목, 하단 '동의하기' 버튼


def _font():
    for p in (r"C:\Windows\Fonts\malgun.ttf", "/usr/share/fonts/truetype/nanum/NanumGothic.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, 15)
    return ImageFont.load_default()


def make_page(lines=120, seed=0):
    """약관처럼 줄마다 길이가 다른 글이 이어진 긴 페이지 (흑백)"""
    rng = np.random.default_rng(seed)
    font = _font()
    words = "개인정보 수집 이용 동의 제3자 제공 위치정보 광고 맞춤형 보관 기간 파기 회원 탈퇴 선택 필수".split()
    line_h = 26
    img = Image.new("L", (W, lines * line_h + 40), 255)
    d = ImageDraw.Draw(img)
    for i in range(lines):
        text = f"제{i + 1}조 " + " ".join(rng.choice(words, size=rng.integers(2, 7)))
        d.text((16, 20 + i * line_h), text, fill=30, font=font)
    return np.array(img)


def viewport(page, y, header="약관 동의", footer="동의하고 계속"):
    """스크롤 위치 y의 화면: 고정 제목 + 본문 + 고정 버튼"""
    body = page[y:y + H - HEADER - FOOTER]
    img = Image.new("L", (W, H), 255)
    img.paste(Image.fromarray(body), (0, HEADER))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, HEADER], fill=240)
    d.text((16, 40), header, fill=0, font=_font())
    d.rectangle([20, H - FOOTER + 20, W - 20, H - 20], fill=60)
    d.text((W // 2 - 50, H - FOOTER + 45), footer, fill=255, font=_font())
    return np.array(img)


def smalls_for(page, ys):
    return [vf.to_small(viewport(page, y)) for y in ys]


def body_h():
    return H - HEADER - FOOTER


class SelectFramesTest(unittest.TestCase):
    def setUp(self):
        self.page = make_page()
        self.max_y = self.page.shape[0] - body_h()

    def assert_covers(self, ys, kept):
        """고른 장면들이 처음부터 끝까지 이어지고 (빈 곳 없음), 이웃끼리 겹치는지"""
        picked = sorted(ys[k] for k in kept)
        self.assertEqual(picked[0], ys[0])
        self.assertGreaterEqual(picked[-1], max(ys) - int(0.08 * H))
        for a, b in zip(picked, picked[1:]):
            self.assertLess(b - a, body_h(), f"{a}→{b} 사이 글이 빠짐")

    def test_offset_finds_scroll_distance(self):
        a, b = smalls_for(self.page, [0, 200])
        dy, err = vf.scroll_offset(a, b)
        self.assertAlmostEqual(dy * W / vf.SMALL_W, 200, delta=8)
        self.assertLess(err, vf.MATCH_ERR)

    def test_offset_scroll_back_is_negative(self):
        a, b = smalls_for(self.page, [300, 150])
        dy, _ = vf.scroll_offset(a, b)
        self.assertLess(dy, 0)

    def test_steady_scroll_keeps_few_frames_without_gaps(self):
        ys = list(range(0, self.max_y + 1, 40))  # 0.25초마다 40px (천천히 스크롤)
        ys[-1:] = [ys[-1], self.max_y]
        kept, info = vf.select_frames(smalls_for(self.page, ys))
        self.assert_covers(ys, kept)
        screens = self.max_y / body_h() + 1
        self.assertLessEqual(len(kept), int(screens / 0.5) + 2)  # 1초마다(B)보다 훨씬 적게
        self.assertLess(len(kept), len(ys) / 3)
        self.assertEqual(info["gaps"], 0)

    def test_pauses_and_scroll_back_add_nothing(self):
        ys = [0] * 8 + list(range(0, 900, 60)) + [900] * 10 + list(range(900, 600, -60)) + list(range(600, 1300, 60))
        kept, _ = vf.select_frames(smalls_for(self.page, ys))
        self.assert_covers(ys, kept)
        self.assertLessEqual(len(kept), 6)

    def test_still_video_keeps_one_frame(self):
        kept, _ = vf.select_frames(smalls_for(self.page, [0] * 20))
        self.assertEqual(kept, [0])

    def test_fast_fling_is_reported_as_gap(self):
        ys = [0, 30, 60, 60 + int(body_h() * 1.4), 60 + int(body_h() * 1.4) + 30]
        kept, info = vf.select_frames(smalls_for(self.page, ys))
        self.assertGreaterEqual(info["gaps"] + info["changes"], 1)
        self.assertIn(3, kept)

    def test_screen_change_starts_new_frame(self):
        other = make_page(seed=7)
        smalls = smalls_for(self.page, [0, 40, 80]) + [vf.to_small(viewport(other, 0, header="개인정보 동의"))] * 4
        kept, info = vf.select_frames(smalls)
        self.assertIn(3, kept)
        self.assertEqual(info["changes"] + (1 if 2 in kept else 0) >= 1, True)

    def test_limit_to_ten(self):
        long_page = make_page(lines=420)
        ys = list(range(0, long_page.shape[0] - body_h(), 40))
        kept, info = vf.select_with_limit(smalls_for(long_page, ys))
        self.assertEqual(len(kept), vf.MAX_FRAMES)
        self.assertTrue(info["truncated"])


if __name__ == "__main__":
    unittest.main(verbosity=1)
