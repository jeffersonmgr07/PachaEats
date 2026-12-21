import hashlib, importlib.util, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location("apk", Path(__file__).resolve().parents[1]/"scripts/verificar-apk.py")
apk=importlib.util.module_from_spec(spec)
spec.loader.exec_module(apk)

class TestRelease(unittest.TestCase):
    def test_verification(self):
        with tempfile.TemporaryDirectory() as folder:
            f=Path(folder)/"app.apk"
            f.write_bytes(b"fixture")
            entry=dict(role="customer",previousApk="old.apk",downloadedApk=f,versionCode=2,version="1.1",
                       expectedCertificate="a"*64,sha256=hashlib.sha256(f.read_bytes()).hexdigest(),
                       url="https://example.org/app.apk",publishedAt="",channel="production",draft=False,prerelease=False)
            old=["com.pachaeats.cliente","1","1.0","a"*64,False]
            new=[old[0],"2","1.1",old[3],False]
            with patch.object(apk,"inspect_apk",side_effect=[old,new]):
                self.assertTrue(apk.verify(entry)["verified"])
            for i,value in enumerate(["com.pachaeats.cliente.qa","1","1.0","b"*64,True]):
                invalid=new.copy()
                invalid[i]=value
                with patch.object(apk,"inspect_apk",side_effect=[old,invalid]), self.assertRaises(ValueError):
                    apk.verify(entry)
            f.write_bytes(b"changed")
            with patch.object(apk,"inspect_apk",side_effect=[old,new]), self.assertRaises(ValueError):
                apk.verify(entry)

if __name__=="__main__":
    unittest.main()
