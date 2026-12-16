package PE_PACKAGE;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.File;
import java.io.FileOutputStream;

// Android's no-backup directory survives updates but is not restored on a new install.
@CapacitorPlugin(name="InstallPreferences")
public class InstallPreferencesPlugin extends Plugin {
    private File marker(){return new File(getContext().getNoBackupFilesDir(),"pe_permissions_reviewed_v1");}
    @PluginMethod public void status(PluginCall call){
        JSObject result=new JSObject();
        result.put("completed",marker().isFile());
        call.resolve(result);
    }
    @PluginMethod public void complete(PluginCall call){
        try(FileOutputStream out=new FileOutputStream(marker())){
            out.write(1);
            out.getFD().sync();
            call.resolve();
        }catch(Exception e){call.reject("No se pudo guardar la configuración de este dispositivo.");}
    }
}
