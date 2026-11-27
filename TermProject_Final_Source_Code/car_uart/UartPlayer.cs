using System;
using System.Collections.Generic;
using System.IO.Ports;
using System.Runtime.InteropServices;
using System.Threading;

// Windows .NET Framework; no Python, NuGet or audio packages required.
class UartPlayer {
    [StructLayout(LayoutKind.Sequential, Pack=2)] struct Format {
        public ushort tag, channels; public uint rate, bytesPerSecond;
        public ushort align, bits, extra;
    }
    [StructLayout(LayoutKind.Sequential)] struct Header {
        public IntPtr data; public uint length, recorded; public UIntPtr user;
        public uint flags, loops; public IntPtr next; public UIntPtr reserved;
    }
    [DllImport("winmm.dll")] static extern uint waveOutOpen(out IntPtr h, uint device, ref Format f, IntPtr cb, IntPtr instance, uint flags);
    [DllImport("winmm.dll")] static extern uint waveOutPrepareHeader(IntPtr h, IntPtr p, uint size);
    [DllImport("winmm.dll")] static extern uint waveOutWrite(IntPtr h, IntPtr p, uint size);
    [DllImport("winmm.dll")] static extern uint waveOutUnprepareHeader(IntPtr h, IntPtr p, uint size);
    [DllImport("winmm.dll")] static extern uint waveOutReset(IntPtr h);
    [DllImport("winmm.dll")] static extern uint waveOutClose(IntPtr h);
    static volatile bool stop;
    static readonly Queue<byte> queue = new Queue<byte>();
    static long received; static int underflows, overruns, minimum=255, maximum=0; static Exception readerError;
    static void Check(uint code) { if(code!=0) throw new Exception("Windows audio error: " + code); }
    public static int Main(string[] args) {
        if(args.Length==0 || args[0]=="--list") {
            Console.WriteLine("Ports: " + String.Join(", ", SerialPort.GetPortNames()));
            Console.WriteLine("Usage: UartPlayer.exe COM4 [--seconds 10] [--capture] [--quiet]"); return 0;
        }
        int seconds=0; bool capture=false, quiet=false;
        for(int i=1;i<args.Length;i++) {
            if(args[i]=="--seconds" && i+1<args.Length) seconds=Int32.Parse(args[++i]);
            else if(args[i]=="--capture") capture=true;
            else if(args[i]=="--quiet") quiet=true;
            else { Console.Error.WriteLine("Unknown argument: " + args[i]); return 1; }
        }
        Console.CancelKeyPress += delegate(object sender, ConsoleCancelEventArgs e) { e.Cancel=true; stop=true; };
        IntPtr audio=IntPtr.Zero; IntPtr[] headers=new IntPtr[4], data=new IntPtr[4];
        bool[] prepared=new bool[4]; uint size=(uint)Marshal.SizeOf(typeof(Header));
        Thread reader=null; SerialPort port=null;
        var started=DateTime.UtcNow;
        try {
            port=new SerialPort(args[0],460800,Parity.None,8,StopBits.One);
            port.ReadTimeout=200; port.ReadBufferSize=65536; port.Handshake=Handshake.None;
            port.Open(); port.DiscardInBuffer();
            reader=new Thread(delegate() {
                byte[] bytes=new byte[4096];
                try {
                    while(!stop) {
                        try {
                            int count=port.Read(bytes,0,bytes.Length);
                            lock(queue) {
                                received+=count;
                                for(int j=0;j<count;j++) {
                                    queue.Enqueue(bytes[j]);
                                    minimum=Math.Min(minimum,bytes[j]); maximum=Math.Max(maximum,bytes[j]);
                                }
                                if(queue.Count>16000) { while(queue.Count>3200) queue.Dequeue(); overruns++; }
                            }
                        } catch(TimeoutException) {}
                    }
                } catch(Exception e) { if(!stop) { readerError=e; stop=true; } }
            }); reader.IsBackground=true;
            Console.WriteLine("{0}: 460800 baud, 32000 Hz unsigned 8-bit mono. Ctrl+C stops.",args[0]);
            // Capture mode verifies transport without opening or sounding speakers.
            if(capture) {
                started=DateTime.UtcNow; reader.Start();
                while(!stop && (seconds==0 || (DateTime.UtcNow-started).TotalSeconds<seconds)) {
                    Thread.Sleep(50); lock(queue) queue.Clear();
                }
            } else {
                Format f=new Format { tag=1, channels=1, rate=32000, bytesPerSecond=32000, align=1, bits=8, extra=0 };
                Check(waveOutOpen(out audio,UInt32.MaxValue,ref f,IntPtr.Zero,IntPtr.Zero,0));
                for(int i=0;i<4;i++) {
                    data[i]=Marshal.AllocHGlobal(640); headers[i]=Marshal.AllocHGlobal((int)size);
                    Marshal.StructureToPtr(new Header { data=data[i], length=640 },headers[i],false);
                    Check(waveOutPrepareHeader(audio,headers[i],size)); prepared[i]=true;
                }
                // Opening a Windows device may take seconds. Begin collection
                // after it is ready so startup does not fill the live buffer.
                port.DiscardInBuffer(); started=DateTime.UtcNow; reader.Start();
                bool primed=false; int slot=0; bool[] queued=new bool[4];
                while(!stop && (seconds==0 || (DateTime.UtcNow-started).TotalSeconds<seconds)) {
                    Header h=(Header)Marshal.PtrToStructure(headers[slot],typeof(Header));
                    if(queued[slot] && (h.flags&1)==0) { Thread.Sleep(1); continue; }
                    byte[] output=new byte[640];
                    lock(queue) {
                        if(!primed && queue.Count>=3200) primed=true;
                        if(primed && queue.Count>=642) {
                            // Adjust by at most 1 sample per 20 ms to track the two clocks.
                            int n=queue.Count>3840 ? 641 : queue.Count<2560 ? 639 : 640;
                            byte[] input=new byte[n]; for(int j=0;j<n;j++) input[j]=queue.Dequeue();
                            for(int j=0;j<640;j++) {
                                double x=j*(n-1)/639.0; int k=(int)x; double frac=x-k;
                                double value=input[k]*(1-frac)+input[Math.Min(k+1,n-1)]*frac;
                                output[j]=quiet ? (byte)128 : (byte)Math.Round(value);
                            }
                        } else {
                            if(primed) underflows++;
                            primed=false; for(int j=0;j<640;j++) output[j]=128;
                        }
                    }
                    Marshal.Copy(output,0,data[slot],640);
                    Check(waveOutWrite(audio,headers[slot],size)); queued[slot]=true; slot=(slot+1)%4;
                }
            }
            if(readerError!=null) throw readerError;
            if(received==0) throw new Exception("No UART samples received. Check FPGA programming and USB connection.");
            return 0;
        } catch(Exception e) { Console.Error.WriteLine(e.Message); return 1; }
        finally {
            stop=true; if(reader!=null && reader.IsAlive) reader.Join(1000);
            if(port!=null) port.Dispose();
            if(audio!=IntPtr.Zero) {
                waveOutReset(audio);
                for(int i=0;i<4;i++) {
                    if(prepared[i]) waveOutUnprepareHeader(audio,headers[i],size);
                    if(headers[i]!=IntPtr.Zero) Marshal.FreeHGlobal(headers[i]);
                    if(data[i]!=IntPtr.Zero) Marshal.FreeHGlobal(data[i]);
                }
                waveOutClose(audio);
            }
            Console.WriteLine("Received={0} bytes, elapsed={1:F2}s, underflows={2}, overruns={3}, range={4}..{5}",received,(DateTime.UtcNow-started).TotalSeconds,underflows,overruns,minimum,maximum);
        }
    }
}
