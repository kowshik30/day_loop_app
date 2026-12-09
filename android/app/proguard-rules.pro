# Room 2.6.1 (pulled in by WorkManager) only keeps database class names.
# R8 full mode also needs the no-argument constructor explicitly retained:
# Room looks up WorkDatabase_Impl.getDeclaredConstructor() during app startup.
-keep class * extends androidx.room.RoomDatabase {
    public <init>();
}

# WorkManager also instantiates input mergers by their no-argument constructor.
-keep class * extends androidx.work.InputMerger {
    public <init>();
}

# Scheduled workers are looked up by their persisted fully qualified class name.
-keep class com.example.day_loop.ReconcileWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
