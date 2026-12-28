//============================================================================
//
//   OpenEmu frontend for Stella
//
//   This program is free software; you can redistribute it and/or modify it
//   under the terms of the GNU General Public License as published by the
//   Free Software Foundation; either version 2 of the License, or (at your
//   option) any later version.
//============================================================================

#ifndef EVENTHANDLER_OPENEMU_HXX
#define EVENTHANDLER_OPENEMU_HXX

#include "EventHandler.hxx"

/**
  Event handler for the OpenEmu plugin.  OpenEmu delivers button state
  directly through the responder protocol, so no platform event queue needs
  to be polled.
*/
class EventHandlerOpenEmu : public EventHandler
{
  public:
    explicit EventHandlerOpenEmu(OSystem& osystem) : EventHandler(osystem) { }
    ~EventHandlerOpenEmu() override = default;

  private:
    void enableTextEvents(bool /*enable*/) override { }
    void pollEvent() override { }

  private:
    EventHandlerOpenEmu() = delete;
    EventHandlerOpenEmu(const EventHandlerOpenEmu&) = delete;
    EventHandlerOpenEmu(EventHandlerOpenEmu&&) = delete;
    EventHandlerOpenEmu& operator=(const EventHandlerOpenEmu&) = delete;
    EventHandlerOpenEmu& operator=(EventHandlerOpenEmu&&) = delete;
};

#endif
