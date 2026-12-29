import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.os.Looper;
import android.util.Base64;
import java.io.ByteArrayOutputStream;

public final class NovaIcons {
    public static void main(String[] args) throws Exception {
        if (args.length == 1 && args[0].equals("--clock")) {
            java.io.BufferedReader input = new java.io.BufferedReader(new java.io.InputStreamReader(System.in));
            while (input.readLine() != null) {
                System.out.println(System.nanoTime() / 1000L);
                System.out.flush();
            }
            return;
        }
        Looper.prepareMainLooper();
        Class<?> type = Class.forName("android.app.ActivityThread");
        Object thread = type.getMethod("systemMain").invoke(null);
        Context context = (Context) type.getMethod("getSystemContext").invoke(thread);
        PackageManager packages = context.getPackageManager();
        for (String name : args) {
            try {
                android.content.pm.ApplicationInfo info = packages.getApplicationInfo(name, 0);
                Drawable icon = packages.getResourcesForApplication(info).getDrawable(info.icon, null);
                Bitmap image = Bitmap.createBitmap(48, 48, Bitmap.Config.ARGB_8888);
                icon.setBounds(0, 0, 48, 48);
                icon.draw(new Canvas(image));
                ByteArrayOutputStream output = new ByteArrayOutputStream();
                image.compress(Bitmap.CompressFormat.PNG, 100, output);
                System.out.println(name + " " + Base64.encodeToString(output.toByteArray(), Base64.NO_WRAP));
                image.recycle();
            } catch (Exception ignored) {
                ignored.printStackTrace();
            }
        }
    }
}
