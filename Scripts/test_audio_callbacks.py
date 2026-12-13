import subprocess
from pathlib import Path
import unittest
from verify_audio_callbacks import verify


class CallbackGuard(unittest.TestCase):
    def fixture(self, instruction):
        return ("_$s14GuitarTunerKit14makeTapHandlerySo16AVAudioPCMBufferCcfU_:\n"
                "0000000100001a20\t" + instruction + "\n"
                "closure #1 in makeInputProbeHandler(AVAudioPCMBuffer):\n"
                "0000000100001a24    ret\n")

    def test_clean_intel_and_arm(self):
        for ins in ("pushq %rbp", "stp x29, x30, [sp, #-16]!"):
            self.assertEqual(verify(self.fixture(ins).splitlines()), 2)

    def test_trap_intel_and_arm(self):
        for ins in ("callq 0x100a // swift_task_isCurrentExecutor", "bl _swift_task_checkIsolated"):
            with self.assertRaisesRegex(ValueError, "isolation"):
                verify(self.fixture(ins).splitlines())

    def test_playback_callback_vs_separate_dispatched_work(self):
        shim = "_$s14GuitarTunerKit14PlaybackEngineC7didPlay33_ACLL_2idySo39AVAudioPlayerNodeCompletionCallbackTypeVYbcACcfU_:\n"
        main = "_$s14GuitarTunerKit14PlaybackEngineC25enqueueRenderedCompletionyyYbScMYccfU_:\n"
        unsafe = "000000010009f894\tbl 0x1004a9c5c ; symbol stub for: _swift_task_isCurrentExecutor\n"
        text = self.fixture("ret") + shim + "0000000100001a28 ret\n" + main + unsafe
        self.assertEqual(verify(text.splitlines()), 3)
        with self.assertRaisesRegex(ValueError, "isolation"):
            verify((self.fixture("ret") + shim + unsafe).splitlines())

    def test_empty_missing_and_unparsed(self):
        for text in ("", "main:\n0000000100001a20 ret\n",
                     "closure #1 in makeTapHandler:\nnot an instruction\n",
                     self.fixture("ret").split("closure #1")[0]):
            with self.assertRaises(ValueError):
                verify(text.splitlines())

    def test_missing_binary(self):
        guard = Path(__file__).with_name("verify-audio-callbacks.sh")
        result = subprocess.run(["bash", str(guard), "/nonexistent/GuitarTunerMac"], capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"Missing executable", result.stderr)


if __name__ == "__main__":
    unittest.main()
