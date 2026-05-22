local ffi = require("ffi")
local omni = require("OmniMIDI")

function SortPairsByDelta(delta_table, event_table)
   local indices = {}
   for i = 1, #delta_table do
      indices[i] = i
   end

   table.sort(indices, function(a, b)
      return delta_table[a] < delta_table[b]
   end)

   local sorted_delta = {}
   local sorted_event = {}
   for _, i in ipairs(indices) do
      table.insert(sorted_delta, delta_table[i])
      table.insert(sorted_event, event_table[i])
   end

   return sorted_delta, sorted_event
end

function Openfiledialog() --use Windows Forms
    local command =
    'powershell -STA -NoProfile -Command ' ..
    '"Add-Type -AssemblyName System.Windows.Forms; ' ..
    '$f=New-Object System.Windows.Forms.OpenFileDialog; ' ..
    '$f.Filter=\'MIDI Files (*.mid;*.midi)|*.mid;*.midi\'; ' ..
    'if($f.ShowDialog() -eq \'OK\'){Write-Output $f.FileName}"'

    local pipe = io.popen(command)

    if not pipe then
        print("Filedialog not found")
        return nil
    end

    local filepath = pipe:read("*a")

    pipe:close()

    filepath = filepath:gsub("[\r\n]", "")

    return filepath
end

function Read_byte(file, bytes) --byte->int(0d)

    local data = file:read(bytes)

    if not data or #data < bytes then
         print("Read error (nil)")
         return nil
    end

    local value = 0

    for i = 1, bytes do
        value = value * 256 + data:byte(i)
    end

    return value
end

function Variable_Length(file) --1~4bytes
   local cnt = 0
   local set = 128
   while set >= 128 do
      local byte = Read_byte(file,1)
      if byte == nil then
         print("Read error (nil)")
         return nil
      end
      set = byte
      cnt = (cnt * 128) + (set % 128)
   end
   return cnt
end

function MIDILoad(path)
   --open file(read binary)
   local midi= io.open(path,"rb")
   if midi == nil then
      --check nil
      print("Can't open file(nil error)")
      return nil --return nil = error
   end
   local byte = midi:read(4)
   if byte == "MThd" then
      print("Loading MIDI FIle")
   else
      print("MThd Header Error")
      return nil
   end

   midi:seek("cur",4)

   FORMAT = Read_byte(midi,2)
   TRACK = Read_byte(midi,2)
   PPQN = Read_byte(midi,2)

   --global var
   print("-------------------")
   print("format : "..FORMAT)
   print("track : "..TRACK)
   print("PPQN : "..PPQN)
   print("-------------------")

   --var
   local delta
   local tempo_event = {}
   local tempo_delta = {}
   local midi_delta = {}
   local midi_event = {}

   --debug
   local nc = 0
   local nc_off = 0
   local sysex = 0

   --track loading
   for idx = 1,TRACK do
      delta = 0
      byte = midi:read(4)
      if byte == "MTrk" then
         print("MIDI Track:"..idx.." Loading...")
         midi:seek("cur",4)
      else
         print("MIDI Track Read Error(MTrk Error) : "..byte)
         return nil
      end

      --track loading
      while 1 do
         delta = delta + Variable_Length(midi)
         byte = string.format("%02X",midi:read(1):byte())
         local temp = byte
         if byte == "FF" then
            byte = string.format("%02X",midi:read(1):byte())
            if byte == "51" then
               midi:seek("cur",1)
               table.insert(tempo_delta,delta)
               table.insert(tempo_event,(60000000/Read_byte(midi,3)))
            elseif byte == "2F" then
               midi:seek("cur",1)
               break
            else
               local pos = Variable_Length(midi)
               midi:seek("cur",pos)
            end
         elseif byte == "F7" or byte == "F0" then
            sysex = sysex + 1
            local pos = Variable_Length(midi)
            midi:seek("cur",pos)

         elseif string.sub(byte,1,1) == "C" or string.sub(byte,1,1) == "D" then
            table.insert(midi_delta,delta)
            table.insert(midi_event,temp..string.format("%02X",midi:read(1):byte()))
         else
            if debug and string.sub(byte,1,1) == "9" then
               nc = nc + 1
            end
            if debug and string.sub(byte,1,1) == "8" then
               nc_off = nc_off + 1
            end
            table.insert(midi_delta,delta)
            table.insert(midi_event,temp..string.format("%04X",midi:read(2):byte()))
         end
      end
   end
   midi:close()

   --sort
   tempo_delta, tempo_event = SortPairsByDelta(tempo_delta, tempo_event)
   midi_delta, midi_event = SortPairsByDelta(midi_delta, midi_event)
   print("Loading sucsses")
   return tempo_delta , tempo_event , midi_delta , midi_event
end

function Play()
   CheckOmni = omni.initialize()
   if not CheckOmni then
      print("OmniMIDI failed , could not initialize stream")
   end
end

print("LDMP version 0.1")
local path = Openfiledialog()
Tdelta , Tevent , Mdelta , Mevent = MIDILoad(path)